package runner;

import haxe.Json;
import runner.Node.Fs;
import runner.Node.Path;
import runner.Node.Process;
import runner.Node.Subprocess;

class Install {
    public static final hostName = "ai_lab_runner";
    public static final extensionId = "ai-lab@spyryto.local";

    public static function register():Void {
        if (Process.platform != "win32") throw "L'installer MVP è per Windows.";
        var script = Path.resolve(Process.argv[1]);
        var directory = Path.dirname(script);
        var launcher = Path.join(directory, "native-host.cmd");
        var manifest = Path.join(directory, "native-host.json");
        // Firefox starts this fixed command. No chat or prompt data is interpolated into the batch file.
        Fs.writeFileSync(launcher, '@echo off\r\nsetlocal DisableDelayedExpansion\r\n"' + escapeBatch(Process.execPath) + '" "' + escapeBatch(script) + '" native\r\n');
        Fs.writeFileSync(manifest, Json.stringify({
            name:hostName, description:"AI-lab Task Runner", path:launcher, type:"stdio",
            allowed_extensions:[extensionId]
        }, null, "  "));
        var result = Subprocess.spawnSync("reg.exe", ["add", "HKCU\\Software\\Mozilla\\NativeMessagingHosts\\" + hostName,
            "/ve", "/t", "REG_SZ", "/d", manifest, "/f"], {
            shell:false, windowsHide:true, encoding:"utf8"
        });
        if (result.status != 0) throw "Registrazione non riuscita: " + result.stderr;
        Process.stdout.write("Host registrato. Caricare extension/manifest.json in about:debugging.\n");
    }

    static function escapeBatch(path:String):String {
        // Percent signs are expanded by cmd even inside a quoted path.
        return StringTools.replace(path, "%", "%%");
    }
}
