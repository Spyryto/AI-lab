package runner;

import haxe.Json;
import runner.Node.Fs;
import runner.Node.Path;
import runner.Node.Process;
import runner.Node.Subprocess;
import tooling.Payload;

class Install {
    public static final hostName = "ai_lab_runner";
    public static final extensionId = "ai-lab@spyryto.local";

    public static function run(args:Array<String>):Void {
        if (args[0] != "--sidebar-closed") throw "Chiudi la sidebar e conferma con install.bat.";
        if (args.length != 1 && (args.length != 3 || args[1] != "--install-dir"))
            throw "Uso: install.bat [--install-dir DIRECTORY]";
        if (Process.platform != "win32") throw "L'installer MVP è per Windows.";
        var source = Path.dirname(Path.resolve(Process.argv[1]));
        var manifest = update(source, new TaskStore(), register, null, args[2]);
        Process.stdout.write("Host registrato. Caricare in about:debugging:\n" + manifest + "\n");
    }

    public static function update(source:String, store:TaskStore, registerHost:String->Void,
            ?promote:(String, String)->Void, ?destination:String):String {
        if (Fs.existsSync(Path.join(source, "native-host.json")))
            throw "Eseguire install.bat dal nuovo pacchetto estratto.";
        return install(store, registerHost, stage -> Payload.copy(stage, file -> Path.join(source, file)),
            source, destination, promote);
    }

    public static function applyRelease(payload:tooling.VerifiedPackage, store:TaskStore, current:String,
            origin:String, ?registerHost:String->Void, ?expectedTarget:String):String {
        return install(store, registerHost == null ? register : registerHost, function(stage) {
            // Another installer may have changed the path without changing the version.
            if ((expectedTarget != null && Updater.identity(origin) != expectedTarget)
                || Updater.installed(store, origin) != current || !tooling.Release.newer(payload.version, current))
                throw "Installazione cambiata o aggiornamento non necessario.";
            payload.extract(stage);
        });
    }

    static function install(store:TaskStore, registerHost:String->Void, prepare:String->Void,
            ?source:String, ?destination:String, ?promote:(String, String)->Void):String {
        var lock = store.installLock();
        Fs.writeFileSync(lock, Std.string(Process.pid), {flag:"wx", mode:384});
        var target:String;
        try {
            store.requireIdleForInstall();
            var previous = InstallPath.selected(store);
            target = destination == null ? previous : InstallPath.absolute(destination);
            InstallPath.validate(store, target, previous, source);
            Fs.mkdirSync(Path.dirname(target), {recursive:true});
            function activate(manifest:String) {
                if (Path.relative(previous, target) == "") registerHost(manifest);
                else switchDirectory(store, previous, target, () -> registerHost(manifest));
            }
            replace(prepare, target, activate, promote == null ? Fs.renameSync : promote);
        } catch (error:Dynamic) {
            Fs.unlinkSync(lock);
            throw error;
        }
        Fs.unlinkSync(lock);
        return Path.join(target, "extension", "manifest.json");
    }

    // Settings stay on the profile volume even when the program lives on another drive.
    static function switchDirectory(store:TaskStore, previous:String, target:String, registerHost:Void->Void):Void {
        var settings = InstallPath.settings(store);
        var work = Fs.mkdtempSync(settings + "-");
        var next = Path.join(work, "next");
        var backup = Path.join(work, "previous");
        var batch = Path.join(previous, "update.bat");
        var disabled = batch + ".disabled";
        var saved = false;
        var switched = false;
        var retired = false;
        try {
            Fs.writeFileSync(next, Json.stringify(target), {flag:"wx", mode:384});
            if (Fs.existsSync(settings)) {
                Fs.copyFileSync(settings, backup);
                saved = true;
            }
            // The legacy launcher always updates the default directory and ignores our settings.
            if (Path.relative(previous, Path.join(store.root, "install")) == "" && Fs.existsSync(batch)
                    && tooling.Release.newer("0.1.13", InstallPath.recognize(previous))) {
                Fs.renameSync(batch, disabled);
                retired = true;
            }
            Fs.renameSync(next, settings);
            switched = true;
            registerHost();
        } catch (error:Dynamic) {
            try {
                if (switched) {
                    if (saved) Fs.renameSync(backup, settings);
                    else Fs.unlinkSync(settings);
                }
                if (retired) Fs.renameSync(disabled, batch);
            } catch (rollback:Dynamic) {
                throw 'Cambio destinazione fallito: $error. Ripristino fallito: $rollback. File conservati in $work';
            }
            cleanup(work);
            throw error;
        }
        cleanup(work);
    }

    static function replace(prepare:String->Void, target:String, registerHost:String->Void,
            promote:(String, String)->Void):Void {
        var previous = Fs.existsSync(target);

        // Sibling directories keep renames on one volume. Generate final paths before switching.
        var work = Fs.mkdtempSync(target + "-");
        var stage = Path.join(work, "stage");
        var backup = Path.join(work, "backup");
        var moved = false;
        var installed = false;
        try {
            prepare(stage);
            Payload.version(stage);
            writeHost(stage, target);
            if (previous) {
                Fs.renameSync(target, backup);
                moved = true;
            }
            promote(stage, target);
            installed = true;
            // Last fallible commit step: a single registry value, never unregistered first.
            registerHost(Path.join(target, "native-host.json"));
        } catch (error:Dynamic) {
            try {
                if (installed) Fs.renameSync(target, stage);
                if (moved) Fs.renameSync(backup, target);
            } catch (rollback:Dynamic) {
                throw 'Installazione fallita: $error. Ripristino fallito: $rollback. File conservati in $work';
            }
            cleanup(work);
            throw error;
        }
        cleanup(work);
    }

    static function cleanup(work:String):Void {
        try {
            Fs.rmSync(work, {recursive:true, force:true});
        } catch (error:Dynamic) {
            Process.stderr.write('Pulizia incompleta in $work: $error\n');
        }
    }

    static function writeHost(stage:String, target:String):Void {
        var script = Path.join(target, "runner.js");
        // Percent signs are expanded by cmd even inside a quoted path.
        var node = StringTools.replace(Process.execPath, "%", "%%");
        var runner = StringTools.replace(script, "%", "%%");
        // cmd also holds a working directory. Parse the entire block before
        // Node replaces this launcher, so cmd never reads its replacement.
        Fs.writeFileSync(Path.join(stage, "native-host.cmd"),
            '@echo off\r\nsetlocal DisableDelayedExpansion\r\ncd /d "%USERPROFILE%" || exit /b 1\r\n'
            + '(\r\n    "$node" "$runner" native\r\n    exit /b\r\n)\r\n');
        Fs.writeFileSync(Path.join(stage, "native-host.json"), Json.stringify({
            name:hostName, description:"AI-lab Task Runner", path:Path.join(target, "native-host.cmd"), type:"stdio",
            allowed_extensions:[extensionId]
        }, null, "  "));
    }

    static function register(manifest:String):Void {
        var result = Subprocess.spawnSync("reg.exe", ["add", "HKCU\\Software\\Mozilla\\NativeMessagingHosts\\" + hostName,
            "/ve", "/t", "REG_SZ", "/d", manifest, "/f"], {
            shell:false, windowsHide:true, encoding:"utf8"
        });
        if (result.status != 0) throw "Registrazione non riuscita: " + result.stderr;
    }
}
