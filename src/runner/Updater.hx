package runner;

import runner.Node.Path;
import runner.Node.Process;
import runner.Node.Subprocess;
import tooling.Payload;
import tooling.Release;

class Updater {
    public static function installed(store:TaskStore):String {
        return Payload.version(Path.join(store.root, "install"));
    }

    public static function information(current:String, release:Release):String {
        if (!Release.newer(release.version, current)) return 'Installata $current. Nessun aggiornamento disponibile.';
        return 'Installata $current. Disponibile ${release.version}.';
    }

    public static function run(checkOnly:Bool):Void {
        var store = new TaskStore();
        var current = installed(store);
        Release.latest().then(function(release) {
            Process.stdout.write(information(current, release) + "\n");
            if (checkOnly || !Release.newer(release.version, current)) return;
            if (Process.platform != "win32") throw "Aggiornamento disponibile solo su Windows.";
            store.requireIdleForInstall();
            var choice = Subprocess.spawnSync("choice.exe", ["/C", "SN", "/N", "/M",
                "Confermi che la sidebar e' chiusa in tutte le finestre e vuoi aggiornare? [S/N] "],
                {shell:false, stdio:"inherit"});
            if (choice.status != 1) {
                Process.stdout.write("Aggiornamento annullato.\n");
                return;
            }
            release.fetchPackage().then(function(payload) {
                var manifest = Install.applyRelease(payload, store, current);
                Process.stdout.write("Aggiornamento completato. Ricarica in about:debugging:\n" + manifest + "\n");
            }).catchError(failure);
        }).catchError(failure);
    }

    static function failure(error:Dynamic):Void {
        Process.stderr.write("Aggiornamento non riuscito: " + Std.string(error) + "\n");
        Process.exitCode = 1;
    }
}
