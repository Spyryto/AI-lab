package runner;

import haxe.Json;
import runner.Node.Child;
import runner.Node.Crypto;
import runner.Node.Fs;
import runner.Node.Path;
import runner.Node.Subprocess;
import shared.Protocol.TaskConfig;
import shared.Protocol.TaskState;
import shared.Protocol.TaskStatus;
import shared.Protocol.Response;

class TaskRunner {
    public final store:TaskStore;
    public var onChange:Response->Void = function(_) {};
    var active:Null<TaskState>;
    var child:Null<Child>;
    var partialLine = "";
    var completed = false;
    var failed = false;
    var cancelled = false;

    public function new(store:TaskStore) {
        this.store = store;
    }

    public function snapshot(?message:String = "", ?kind:String = "state"):Response {
        return {
            kind:kind,
            task:active == null ? store.status() : active,
            message:message,
            locked:store.locked(),
            canCancel:child != null
        };
    }

    public function start(config:TaskConfig):Void {
        if (active != null || store.locked()) throw "Un task è già attivo o da verificare.";
        validate(config);
        var command = CodexCommand.resolve(config);
        var args = command.arguments(config);
        var task:TaskState = {
            id:Crypto.randomUUID(), config:config, status:TaskStatus.Running,
            startedAt:Date.now().getTime(), durationMs:0, exitCode:null, threadId:null, usage:null,
            result:"", stdoutTail:"", stderrTail:"", detail:""
        };
        store.acquire(task.id);
        try {
            store.initialize(task);
        } catch (error:Dynamic) {
            store.release(task.id);
            throw error;
        }
        active = task;
        partialLine = "";
        completed = failed = cancelled = false;
        try {
            var process = Subprocess.spawn(command.executable, args, {
                cwd:config.directory, shell:false, windowsHide:true, stdio:["pipe", "pipe", "pipe"]
            });
            child = process;
            process.stdout.setEncoding("utf8").on("data", readStdout);
            process.stderr.setEncoding("utf8").on("data", readStderr);
            process.stdin.on("error", function(error:Dynamic) {
                if (active != null) active.detail = "Invio del prompt: " + Std.string(error);
            });
            process.on("error", function(error:Dynamic) {
                if (active != null) {
                    active.detail = "Errore di processo: " + Std.string(error);
                    finish(null, null);
                }
            });
            process.on("close", finish);
            process.stdin.end(config.prompt);
            publish();
        } catch (error:Dynamic) {
            task.detail = Std.string(error);
            finish(null, null);
        }
    }

    public function cancel():Void {
        if (child == null) throw "Nessun processo locale da interrompere.";
        cancelled = true;
        child.kill("SIGTERM");
    }

    public function acknowledge():Void {
        if (active != null) throw "Task ancora attivo.";
        store.acknowledgeUnknown();
        onChange(snapshot());
    }

    function readStdout(chunk:String):Void {
        if (active == null) return;
        store.append(active.id, "stdout", chunk);
        active.stdoutTail = tail(active.stdoutTail + chunk, 12000);
        partialLine += chunk;
        var end = partialLine.indexOf("\n");
        while (end >= 0) {
            var line = partialLine.substr(0, end);
            partialLine = partialLine.substr(end + 1);
            readEvent(line);
            end = partialLine.indexOf("\n");
        }
        // Full logs remain on disk. A malformed stream must not grow the in-memory buffer indefinitely.
        if (partialLine.length > 2000000) {
            partialLine = "";
            active.detail = "Riga JSONL troppo lunga: consultare stdout.log.";
        }
        publish();
    }

    function readStderr(chunk:String):Void {
        if (active == null) return;
        store.append(active.id, "stderr", chunk);
        active.stderrTail = tail(active.stderrTail + chunk, 8000);
        publish();
    }

    function readEvent(line:String):Void {
        if (StringTools.trim(line) == "" || active == null) return;
        var event:Dynamic;
        try {
            event = Json.parse(line);
        } catch (_:Dynamic) {
            return;
        }
        if (event == null || !Reflect.isObject(event)) return;
        switch (Reflect.field(event, "type")) {
            case "thread.started":
                active.threadId = Reflect.field(event, "thread_id");
            case "turn.completed":
                completed = true;
                var usage:Dynamic = Reflect.field(event, "usage");
                if (usage != null) {
                    active.usage = {
                        input_tokens:tokenField(usage, "input_tokens"),
                        output_tokens:tokenField(usage, "output_tokens"),
                        cached_input_tokens:tokenField(usage, "cached_input_tokens")
                    };
                }
            case "turn.failed":
                failed = true;
            case "item.completed":
                var item:Dynamic = Reflect.field(event, "item");
                if (item != null && Reflect.field(item, "type") == "agent_message") {
                    var message:Dynamic = Reflect.field(item, "text");
                    if (Std.isOfType(message, String)) active.result = tail(message, 24000);
                }
            default:
        }
    }

    function finish(code:Null<Int>, signal:Null<String>):Void {
        var task = active;
        if (task == null) return;
        readEvent(partialLine);
        partialLine = "";
        task.exitCode = code;
        task.durationMs = Date.now().getTime() - task.startedAt;
        if (cancelled || signal != null) {
            task.status = task.config.cloud ? TaskStatus.Unknown : TaskStatus.Interrupted;
            task.detail = task.config.cloud ? "CLI interrotta; il task Cloud potrebbe essere ancora attivo." : "Processo interrotto.";
        } else if (failed) {
            task.status = TaskStatus.Failed;
        } else if (code == 0 && completed) {
            task.status = TaskStatus.Succeeded;
        } else if (task.config.cloud || code == 0) {
            // A successful CLI exit is not evidence that a remote task has finished.
            task.status = TaskStatus.Unknown;
            task.detail = "Nessun evento terminale affidabile; verificare lo stato di Codex.";
        } else {
            task.status = TaskStatus.Failed;
        }
        store.save(task);
        active = null;
        child = null;
        if (task.status != TaskStatus.Unknown) store.release(task.id);
        onChange(snapshot());
    }

    function publish():Void {
        if (active != null) {
            active.durationMs = Date.now().getTime() - active.startedAt;
            store.save(active);
        }
        onChange(snapshot());
    }

    static function validate(config:TaskConfig):Void {
        if (config == null) throw "Configurazione mancante.";
        for (field in ["directory", "prompt", "codexPath", "model", "environment"]) {
            if (!Std.isOfType(Reflect.field(config, field), String)) throw "Campo non valido: " + field;
        }
        if (!Std.isOfType(config.cloud, Bool)) throw "Configurazione Cloud non valida.";
        if (StringTools.trim(config.prompt) == "" || config.prompt.length > 100000) throw "Prompt vuoto o troppo lungo.";
        if (StringTools.trim(config.directory) == "") throw "Indicare la directory di lavoro.";
        config.directory = Path.resolve(config.directory);
        if (!Fs.existsSync(config.directory) || !Fs.statSync(config.directory).isDirectory()) throw "Directory di lavoro non valida.";
        if (StringTools.startsWith(config.model, "-") || StringTools.startsWith(config.environment, "-")) throw "Modello o ambiente non valido.";
    }

    static function tail(text:String, length:Int):String {
        return text.length > length ? text.substr(text.length - length) : text;
    }

    static function tokenField(usage:Dynamic, field:String):Null<Int> {
        var value:Dynamic = Reflect.field(usage, field);
        return Std.isOfType(value, Int) ? value : null;
    }
}
