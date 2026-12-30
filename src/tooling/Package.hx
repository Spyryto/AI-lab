package tooling;

import runner.Node.Fs;
import runner.Node.Path;
import runner.Node.Process;

class Package {
    static function main():Void {
        var destination = "build/package";
        Fs.rmSync(destination, {recursive:true, force:true});
        Fs.mkdirSync(Path.join(destination, "extension"), {recursive:true});
        for (file in ["manifest.json", "sidebar.html", "sidebar.css"]) {
            copy(Path.join("extension", file), Path.join(destination, "extension", file));
        }
        copy("build/sidebar.js", Path.join(destination, "extension", "sidebar.js"));
        copy("build/page-probe.js", Path.join(destination, "extension", "page-probe.js"));
        copy("build/runner.js", Path.join(destination, "runner.js"));
        Fs.mkdirSync(Path.join(destination, "diagnostics"), {recursive:true});
        copy("build/fake-codex.js", Path.join(destination, "diagnostics", "fake-codex.js"));
        copy("install.bat", Path.join(destination, "install.bat"));
        copy("USAGE.md", Path.join(destination, "USAGE.md"));
        Process.stdout.write("Pacchetto pronto in " + destination + "\n");
    }

    static function copy(source:String, destination:String):Void {
        Fs.copyFileSync(source, destination);
    }
}
