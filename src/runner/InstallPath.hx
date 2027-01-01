package runner;

import haxe.Json;
import runner.Node.Fs;
import runner.Node.Path;
import runner.Node.Process;
import tooling.Payload;

class InstallPath {
    public static function settings(store:TaskStore):String {
        return Path.join(store.root, "install-dir.json");
    }

    public static function selected(store:TaskStore):String {
        var file = settings(store);
        var stat = Fs.lstatSync(file, {throwIfNoEntry:false});
        if (stat == null) return Path.resolve(store.root, "install");
        if (!stat.isFile()) throw "Configurazione di installazione non valida.";
        return absolute(Json.parse(Fs.readFileSync(file, "utf8")));
    }

    public static function absolute(value:String):String {
        if (!Std.isOfType(value, String) || !Path.isAbsolute(value))
            throw "Specificare una directory assoluta.";
        if (Process.platform == "win32") {
            if (!~/^[a-zA-Z]:[\\\/]/.match(value)) throw "Specificare un percorso con unità.";
            for (part in ~/[\\\/]/g.split(value.substr(3))) {
                if (~/[<>:"|?*\x00-\x1f]|[. ]$/.match(part) || ~/^(con|prn|aux|nul|com[1-9]|lpt[1-9])(\.|$)/i.match(part))
                    throw "Percorso Windows non valido.";
            }
        }
        var target = Path.resolve(value);
        if (Path.dirname(target) == target) throw "Impossibile installare nella radice.";
        return target;
    }

    // Resolve existing ancestors before creating anything, including junctions and short Windows names.
    static function canonical(path:String):String {
        var parent = Path.dirname(path);
        if (parent == path || Fs.lstatSync(path, {throwIfNoEntry:false}) != null)
            return Fs.realpathSync(path);
        return Path.join(canonical(parent), Path.basename(path));
    }

    static function contains(parent:String, child:String):Bool {
        var relative = Path.relative(parent, child);
        return !Path.isAbsolute(relative) && relative != ".." && !StringTools.startsWith(relative, ".." + Path.sep);
    }

    static function overlaps(a:String, b:String):Bool {
        return contains(a, b) || contains(b, a);
    }

    public static function validate(store:TaskStore, target:String, previous:String, source:Null<String>):Void {
        var root = Fs.realpathSync(store.root);
        var actual = canonical(target);
        var standard = Path.join(root, "install");
        var data = Path.resolve(store.root);
        if ((overlaps(data, target) && Path.relative(Path.join(data, "install"), target) != "")
            || (overlaps(root, actual) && Path.relative(standard, actual) != ""))
            throw "Destinazione sovrapposta ai dati utente.";
        if (source != null && (overlaps(Path.resolve(source), target) || overlaps(Fs.realpathSync(source), actual)))
            throw "Usare una destinazione separata dal pacchetto estratto.";
        if (Path.relative(previous, target) != "" && (overlaps(previous, target)
            || (Fs.existsSync(previous) && overlaps(Fs.realpathSync(previous), actual))))
            throw "Destinazione sovrapposta all'installazione precedente.";
        if (Fs.lstatSync(target, {throwIfNoEntry:false}) != null) recognize(target);
    }

    // Never discard extra files, even when a native manifest was copied into the directory.
    public static function recognize(target:String):String {
        var expected = Payload.files.concat(["native-host.cmd", "native-host.json"]);
        function inspect(directory:String, prefix:String) {
            if (!Fs.lstatSync(directory).isDirectory()) throw "Directory non valida: " + directory;
            for (name in Fs.readdirSync(directory)) {
                var file = Path.join(directory, name);
                var relative = prefix + name;
                if (relative == "extension" || relative == "diagnostics") {
                    inspect(file, relative + "/");
                } else {
                    if (relative == "update.bat.disabled") relative = "update.bat";
                    if (!expected.remove(relative) || !Fs.lstatSync(file).isFile())
                        throw "File non riconosciuto: " + file;
                }
            }
        }
        inspect(target, "");
        if (expected.length != 0) throw "Cartella di installazione non riconosciuta: " + target;
        var host = Json.parse(Fs.readFileSync(Path.join(target, "native-host.json"), "utf8"));
        if (host.name != Install.hostName || Path.relative(host.path, Path.join(target, "native-host.cmd")) != "")
            throw "Host nativo non riconosciuto.";
        return Payload.version(target);
    }
}
