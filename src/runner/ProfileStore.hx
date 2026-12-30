package runner;

import haxe.Json;
import runner.Node.Fs;
import runner.Node.Path;
import shared.Protocol.ProfileData;

class ProfileStore {
    final path:String;

    public function new(root:String) {
        path = Path.join(root, "profiles.json");
    }

    public function read():Null<ProfileData> {
        if (!Fs.existsSync(path)) return null;
        return validate(Json.parse(Fs.readFileSync(path, "utf8")));
    }

    public function write(data:ProfileData):Void {
        TaskStore.atomicWrite(path, Json.stringify(validate(data), null, "  "));
    }

    static function validate(data:ProfileData):ProfileData {
        if (data == null || !Std.isOfType(data.items, Array) || data.items.length > 200 ||
            !Std.isOfType(data.selected, String)) throw "Configurazione profili non valida.";
        var ids = new Map<String, Bool>();
        for (profile in data.items) {
            if (profile == null || profile.config == null || !Std.isOfType(profile.id, String) ||
                !~/^saved-[0-9]+$/.match(profile.id) || ids.exists(profile.id) ||
                !Std.isOfType(profile.name, String) || StringTools.trim(profile.name) == "")
                throw "Profilo non valido.";
            ids.set(profile.id, true);
            for (field in ["directory", "codexPath", "model", "environment"]) {
                if (!Std.isOfType(Reflect.field(profile.config, field), String)) throw "Configurazione profilo non valida.";
            }
            if (!Std.isOfType(profile.config.cloud, Bool)) throw "Modalità profilo non valida.";
            if (profile.config.branch != null && profile.config.branch != "" && !RemoteBranches.validName(profile.config.branch))
                throw "Ramo del profilo non valido.";
            profile.config.prompt = "";
            profile.config.branchCommit = "";
        }
        if (!ids.exists(data.selected) && ["fake", "local", "cloud"].indexOf(data.selected) < 0)
            data.selected = "fake";
        return data;
    }
}
