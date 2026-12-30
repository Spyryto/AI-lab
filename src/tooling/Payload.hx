package tooling;

import runner.Node.Fs;
import runner.Node.Path;

// Only these files cross the boundary from an extracted package to the user install.
class Payload {
    public static final files = [
        "install.bat", "update.bat", "USAGE.md", "runner.js", "diagnostics/fake-codex.js",
        "extension/manifest.json", "extension/sidebar.html", "extension/sidebar.css",
        "extension/sidebar.js", "extension/page-probe.js"
    ];

    public static function copy(destination:String, source:String->String):Void {
        for (file in files) {
            var target = Path.join(destination, file);
            Fs.mkdirSync(Path.dirname(target), {recursive:true});
            Fs.copyFileSync(source(file), target);
        }
    }

    public static function version(directory:String):String {
        var path = Path.join(directory, "extension", "manifest.json");
        var manifest = haxe.Json.parse(Fs.readFileSync(path, "utf8"));
        var version:String = manifest.version;
        if (!Std.isOfType(version, String) || !~/^[0-9]+(\.[0-9]+)+$/.match(version))
            throw "Versione manifest non valida.";
        if (manifest.browser_specific_settings.gecko.id != runner.Install.extensionId)
            throw "ID estensione incompatibile.";
        return version;
    }
}
