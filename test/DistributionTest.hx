import haxe.io.Bytes;
import haxe.io.BytesInput;
import runner.Install;
import runner.Node.Fs;
import runner.Node.Path;
import runner.TaskStore;
import tooling.Package;
import tooling.Payload;

class DistributionTest {
    static function fails(action:Void->Void):Bool {
        try {
            action();
            return false;
        } catch (_:Dynamic) {
            return true;
        }
    }

    public static function run(root:String, check:(Bool, String)->Void):Void {
        var name = "ai-lab-windows-" + Payload.version(".");
        Package.assemble(root, name);
        var source = Path.join(root, "package");
        var archive = Path.join(root, "release", name + ".zip");
        var bytes = Bytes.ofHex(Fs.readFileSync(archive, "hex"));
        var checksum = haxe.crypto.Sha256.make(bytes).toHex() + "  " + name + ".zip\n";
        check(Fs.readFileSync(archive + ".sha256", "utf8") == checksum, "SHA-256 dello ZIP versionato");
        var entries = haxe.zip.Reader.readZip(new BytesInput(bytes));
        var expected = Payload.files.copy();
        for (entry in entries) {
            check(expected.remove(entry.fileName) &&
                entry.data.toHex() == Fs.readFileSync(Path.join(source, entry.fileName), "hex"),
                "file identico nello ZIP: " + entry.fileName);
        }
        check(expected.length == 0 && !Fs.existsSync(Path.join(source, name + ".zip")), "artifact CI senza ZIP annidato");

        var store = new TaskStore(Path.join(root, "user with spaces"));
        var target = Path.join(store.root, "install");
        var profile = Path.join(store.root, "profiles.json");
        Fs.writeFileSync(profile, "original");
        Fs.writeFileSync(Path.join(source, "profiles.json"), "ignored");
        var registered = "";
        function register(path:String):Void {
            registered = path;
            check(fails(() -> store.acquire("concurrent")) && !store.locked(), "avvio concorrente respinto");
        }
        function reject(_:String):Void {
            throw "registro non disponibile";
        }
        function update():Void {
            Install.update(source, store, register);
        }
        check(fails(() -> Install.update(source, store, reject)) && !Fs.existsSync(target), "rollback prima installazione");
        var manifest = Install.update(source, store, register);
        check(manifest == Path.join(target, "extension", "manifest.json") && Fs.existsSync(manifest), "manifest Firefox stabile");
        var host = haxe.Json.parse(Fs.readFileSync(registered, "utf8"));
        var script = Path.join(target, "runner.js");
        check(registered == Path.join(target, "native-host.json") && host.path == Path.join(target, "native-host.cmd")
            && Fs.readFileSync(host.path, "utf8").indexOf(script) >= 0, "host e launcher stabili");
        if (runner.Node.Process.platform == "win32") {
            // Simulate Firefox launching the batch with the install directory as cwd.
            // This stand-in for the bundled host must be able to move its own tree.
            Fs.writeFileSync(script, "const fs = require('node:fs');\n"
                + "fs.renameSync(__dirname, __dirname + '-moved');\n"
                + "fs.renameSync(__dirname + '-moved', __dirname);\n"
                + "process.stdout.write('moved');\n");
            var launched = runner.Node.Subprocess.spawnSync("cmd.exe", ["/d", "/c", "native-host.cmd"],
                {cwd:target, shell:false, windowsHide:true, encoding:"utf8", timeout:10000});
            check(launched.status == 0 && launched.stdout == "moved", "launcher durante sostituzione Windows");
        }
        Fs.writeFileSync(script, "old");
        Fs.writeFileSync(store.installLock(), "other");
        check(fails(update) && Fs.readFileSync(store.installLock(), "utf8") == "other", "secondo installer respinto");
        Fs.unlinkSync(store.installLock());
        var lock = Path.join(store.root, "active.json");
        Fs.writeFileSync(lock, "invalid");
        check(fails(update) && Fs.readFileSync(lock, "utf8") == "invalid", "lock anche illeggibile preservato");
        Fs.unlinkSync(lock);
        var id = runner.Node.Crypto.randomUUID();
        var task = Path.join(store.root, "tasks", id);
        Fs.mkdirSync(task, {recursive:true});
        var state = Path.join(task, "state.json");
        Fs.writeFileSync(Path.join(store.root, "latest.json"), id);
        Fs.writeFileSync(state, haxe.Json.stringify({id:id, status:"running"}));
        check(fails(update), "task running senza lock respinto");
        Fs.writeFileSync(state, haxe.Json.stringify({id:id, status:"unknown"}));
        check(fails(update), "stato incerto senza lock respinto");
        Fs.writeFileSync(lock, haxe.Json.stringify({id:id, pid:runner.Node.Process.ppid}));
        check(fails(() -> store.acknowledgeUnknown(id)) && store.locked(), "processo attivo mantiene il lock");
        Fs.unlinkSync(lock);
        Fs.writeFileSync(store.installLock(), "other");
        check(fails(() -> store.acknowledgeUnknown(id)), "conferma concorrente respinta");
        Fs.unlinkSync(store.installLock());
        check(fails(() -> store.acknowledgeUnknown("other")), "conferma obsoleta respinta");
        store.acknowledgeUnknown(id);
        check(store.status().status == "unknown" && store.status().inactiveConfirmedFor == id, "verifica senza lock");
        update();
        Fs.writeFileSync(script, "old");
        Fs.writeFileSync(state, "{}");
        check(fails(update), "stato incompleto respinto");
        Fs.writeFileSync(state, haxe.Json.stringify({id:id, status:"succeeded"}));
        check(fails(() -> Install.update(source, store, reject)) && Fs.readFileSync(script, "utf8") == "old",
            "rollback dopo registrazione fallita");
        var reachedSwitch = false;
        function failSwitch(stage:String, destination:String):Void {
            reachedSwitch = Fs.existsSync(stage) && !Fs.existsSync(destination);
            throw "sostituzione negata";
        }
        check(fails(() -> Install.update(source, store, register, failSwitch)) && reachedSwitch
            && Fs.readFileSync(script, "utf8") == "old", "rollback dopo sostituzione fallita");
        var batch = Path.join(source, "install.bat");
        Fs.unlinkSync(batch);
        check(fails(update) && Fs.readFileSync(script, "utf8") == "old", "staging incompleto senza sostituzione");
        Fs.copyFileSync("install.bat", batch);
        update();
        check(Fs.readFileSync(script, "utf8") == Fs.readFileSync("build/runner.js", "utf8")
            && !Fs.existsSync(store.installLock()), "aggiornamento completato");
        check(!Fs.existsSync(Path.join(target, "profiles.json")) && Fs.readFileSync(profile, "utf8") == "original"
            && Fs.readFileSync(state, "utf8") == haxe.Json.stringify({id:id, status:"succeeded"})
            && Fs.readFileSync(Path.join(store.root, "latest.json"), "utf8") == id, "profili e stato invariati");

        var unknown = Path.join(root, "unknown");
        Fs.mkdirSync(unknown, {recursive:true});
        Fs.copyFileSync(registered, Path.join(unknown, "native-host.json"));
        var extra = Path.join(target, "extension", "personal.txt");
        Fs.writeFileSync(extra, "keep");
        check(fails(update) && Fs.readFileSync(extra, "utf8") == "keep", "file estraneo preservato");
        Fs.unlinkSync(extra);
        for (invalid in ["", "relative", unknown, source, Path.join(source, "nested"), root,
                store.root, Path.join(store.root, "inbox", "program"), Path.join(target, "nested"), profile]) {
            check(fails(() -> Install.update(source, store, register, null, invalid))
                && !Fs.existsSync(store.installLock()), "destinazione respinta: " + invalid);
        }
        if (runner.Node.Process.platform == "win32") {
            for (invalid in ["C:", "C:\\", "C:\\Tools.\\AI-lab", "C:\\NUL", "C:\\Tools:stream"])
                check(fails(() -> runner.InstallPath.absolute(invalid)), "percorso Windows respinto: " + invalid);
        }
        var settings = runner.InstallPath.settings(store);
        Fs.writeFileSync(settings, "invalid");
        check(fails(update) && Fs.readFileSync(settings, "utf8") == "invalid",
            "configurazione illeggibile non causa ritorno al percorso predefinito");
    }
}
