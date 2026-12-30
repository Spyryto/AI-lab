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

    public static function run(sidebarClosed:Bool):Void {
        if (!sidebarClosed) throw "Chiudi la sidebar e conferma con install.bat.";
        if (Process.platform != "win32") throw "L'installer MVP è per Windows.";
        var source = Path.dirname(Path.resolve(Process.argv[1]));
        var manifest = update(source, new TaskStore(), register);
        Process.stdout.write("Host registrato. Caricare in about:debugging:\n" + manifest + "\n");
    }

    public static function update(source:String, store:TaskStore, registerHost:String->Void,
            ?promote:(String, String)->Void):String {
        var target = Path.join(store.root, "install");
        if (Path.resolve(source) == Path.resolve(target)) throw "Eseguire install.bat dal nuovo pacchetto estratto.";
        return install(store, registerHost, stage -> Payload.copy(stage, file -> Path.join(source, file)), promote);
    }

    public static function applyRelease(payload:tooling.VerifiedPackage, store:TaskStore, current:String,
            ?registerHost:String->Void):String {
        return install(store, registerHost == null ? register : registerHost, function(stage) {
            // Another installer may have finished during confirmation or download.
            if (Updater.installed(store) != current || !tooling.Release.newer(payload.version, current))
                throw "Versione installata cambiata o aggiornamento non necessario.";
            payload.extract(stage);
        });
    }

    static function install(store:TaskStore, registerHost:String->Void, prepare:String->Void,
            ?promote:(String, String)->Void):String {
        var target = Path.join(store.root, "install");
        var lock = store.installLock();
        Fs.writeFileSync(lock, Std.string(Process.pid), {flag:"wx", mode:384});
        try {
            store.requireIdleForInstall();
            replace(prepare, target, registerHost, promote == null ? Fs.renameSync : promote);
        } catch (error:Dynamic) {
            Fs.unlinkSync(lock);
            throw error;
        }
        Fs.unlinkSync(lock);
        return Path.join(target, "extension", "manifest.json");
    }

    static function replace(prepare:String->Void, target:String, registerHost:String->Void,
            promote:(String, String)->Void):Void {
        var previous = Fs.existsSync(target);
        if (previous && !Fs.existsSync(Path.join(target, "native-host.json")))
            throw "Cartella di installazione non riconosciuta: " + target;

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
        Fs.writeFileSync(Path.join(stage, "native-host.cmd"),
            '@echo off\r\nsetlocal DisableDelayedExpansion\r\n"$node" "$runner" native\r\n');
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
