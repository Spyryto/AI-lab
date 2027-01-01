package runner;

import haxe.Json;
import runner.Node.Fs;
import runner.Node.Path;
import runner.Node.Crypto;
import runner.Node.Process;
import runner.Node.Os;
import shared.Protocol.TaskState;
import shared.Protocol.TaskStatus;

typedef Lease = {
    var id:String;
    var pid:Int;
}

class TaskStore {
    public final root:String;
    final lockPath:String;
    final latestPath:String;

    public function new(?root:String) {
        this.root = root == null ? Path.join(Os.homedir(), ".ai-lab") : root;
        Fs.mkdirSync(this.root, {recursive:true, mode:448});
        lockPath = Path.join(this.root, "active.json");
        latestPath = Path.join(this.root, "latest.json");
    }

    public function locked():Bool return Fs.existsSync(lockPath);

    public function installLock():String return Path.join(root, "install.lock");

    public function requireIdleForInstall():Void {
        if (locked()) throw "Task attivo o lock presente. Verificare il runner prima di aggiornare.";
        requireKnownStatus();
    }

    function marker(origin:String, assignment:String):String {
        var key = haxe.crypto.Sha256.encode(Json.stringify([origin, assignment]));
        return Path.join(root, "inbox", key);
    }

    public function alreadyStarted(origin:String, assignment:String):Bool {
        return Fs.existsSync(marker(origin, assignment));
    }

    // Called with active.json held, before resolving the CLI. Even an empty
    // marker left by a crash counts as an attempt. Never delete it on failure.
    public function recordStart(origin:String, assignment:String, automatic:Bool):Void {
        Fs.mkdirSync(Path.join(root, "inbox"), {recursive:true, mode:448});
        var path = marker(origin, assignment);
        try {
            Fs.writeFileSync(path, "", {flag:"wx", mode:384});
        } catch (error:Dynamic) {
            if (Reflect.field(error, "code") != "EEXIST") throw error;
            if (automatic) throw "Incarico già avviato. È possibile solo un nuovo avvio manuale.";
        }
    }

    public function requireKnownStatus():Void {
        // Our new lease hides the previous task from status().
        if (!Fs.existsSync(latestPath)) return;
        var previous = readTask(Fs.readFileSync(latestPath, "utf8"));
        if (previous == null || !shared.Protocol.TaskSafety.inactive(previous))
            throw "Stato precedente incerto. Verifica il task prima di avviare o aggiornare.";
    }

    public function acquire(id:String):Void {
        // An exclusive create prevents a second runner process from starting another task.
        try {
            Fs.writeFileSync(lockPath, Json.stringify({id:id, pid:Process.pid}), {flag:"wx", mode:384});
        } catch (error:Dynamic) {
            if (locked()) throw "Un task è già attivo o da verificare. Nessun nuovo avvio.";
            throw error;
        }
        // Both contenders create their own lock before checking the other one.
        if (Fs.existsSync(installLock())) {
            release(id);
            throw "Installazione in corso.";
        }
    }

    public function initialize(task:TaskState):Void {
        Fs.mkdirSync(taskDirectory(task.id), {recursive:true, mode:448});
        save(task);
        atomicWrite(latestPath, task.id);
    }

    public function append(id:String, stream:String, chunk:String):Void {
        Fs.appendFileSync(Path.join(taskDirectory(id), stream + ".log"), chunk);
    }

    public function save(task:TaskState):Void {
        atomicWrite(Path.join(taskDirectory(task.id), "state.json"), Json.stringify(task, null, "  "));
    }

    public function status():Null<TaskState> {
        var lease = readLease();
        var id = lease != null ? lease.id : (Fs.existsSync(latestPath) ? Fs.readFileSync(latestPath, "utf8") : null);
        if (id == null) return null;
        var task = readTask(id);
        if (task != null && task.status == TaskStatus.Running && (lease == null || !alive(lease.pid))) {
            task.status = TaskStatus.Unknown;
            task.inactiveConfirmedFor = null;
            task.detail = "Connessione con il runner persa. Verificare Codex prima di avviare un altro task.";
        }
        return task;
    }

    public function release(id:String):Void {
        var lease = readLease();
        if (lease != null && lease.id == id && lease.pid == Process.pid) {
            Fs.unlinkSync(lockPath);
        }
    }

    public function acknowledgeUnknown(?expectedId:String):Void {
        // Serialize confirmations with installers. A concurrent start must also
        // check this guard before it can replace latest.json.
        var guard = installLock();
        Fs.writeFileSync(guard, Std.string(Process.pid), {flag:"wx", mode:384});
        try {
            var lease = readLease();
            var id = Fs.readFileSync(latestPath, "utf8");
            if ((expectedId != null && expectedId != id) || (lease != null && lease.id != id))
                throw "Task cambiato. Aggiorna lo stato.";
            if (lease != null && lease.pid != Process.pid && alive(lease.pid))
                throw "Il runner che possiede il task è ancora attivo.";
            var task = status();
            if (task == null || task.id != id || task.status != TaskStatus.Unknown)
                throw "Task attivo o stato non verificabile.";
            task.inactiveConfirmedFor = id;
            save(task);
            if (lease != null) Fs.unlinkSync(lockPath);
        } catch (error:Dynamic) {
            Fs.unlinkSync(guard);
            throw error;
        }
        Fs.unlinkSync(guard);
    }

    function readLease():Null<Lease> {
        if (!locked()) return null;
        var lease:Lease = Json.parse(Fs.readFileSync(lockPath, "utf8"));
        if (!Std.isOfType(lease.id, String) || !Std.isOfType(lease.pid, Int) || lease.pid <= 0) throw "Lock non valido: verificare manualmente active.json.";
        return lease;
    }

    function readTask(id:String):Null<TaskState> {
        var path = Path.join(taskDirectory(id), "state.json");
        if (!Fs.existsSync(path)) return null;
        var task:TaskState = Json.parse(Fs.readFileSync(path, "utf8"));
        if (task == null || task.id != id) throw "Stato task non valido.";
        return task;
    }

    function taskDirectory(id:String):String {
        if (!~/^[0-9a-f-]{36}$/.match(id)) throw "ID task non valido.";
        return Path.join(root, "tasks", id);
    }

    static function alive(pid:Int):Bool {
        try {
            Process.kill(pid, 0);
            return true;
        } catch (error:Dynamic) {
            // A permission error is not proof that the process is dead.
            return Reflect.field(error, "code") != "ESRCH";
        }
    }

    public static function atomicWrite(path:String, data:String):Void {
        var temporary = path + "." + Crypto.randomUUID() + ".tmp";
        Fs.writeFileSync(temporary, data, {mode:384});
        Fs.renameSync(temporary, path);
    }
}
