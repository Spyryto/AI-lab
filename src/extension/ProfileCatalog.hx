package extension;

import shared.Protocol.Profile;
import shared.Protocol.ProfileData;
import shared.Protocol.TaskConfig;

class ProfileCatalog {
    var saved:Array<Profile> = [];
    var selected = "fake";

    public function new() {}

    static function copyProfile(profile:Profile):Profile {
        var config:TaskConfig = Reflect.copy(profile.config);
        config.prompt = "";
        return {id:profile.id, name:profile.name, config:config};
    }

    public function list():Array<Profile> {
        return Profiles.defaults().concat(saved.map(copyProfile));
    }

    public function find(id:String):Null<Profile> {
        for (profile in list()) if (profile.id == id) return profile;
        return null;
    }

    public function current():Null<Profile> {
        return find(selected);
    }

    public function restore(data:ProfileData):Null<Profile> {
        saved = data.items.map(copyProfile);
        return select(data.selected);
    }

    public function select(id:String):Null<Profile> {
        var profile = find(id);
        if (profile != null) selected = id;
        return profile;
    }

    public function save(id:String, name:String, config:TaskConfig):Void {
        // Anche una modifica sposta il profilo in fondo alla lista.
        saved = saved.filter(profile -> profile.id != id);
        saved.push(copyProfile({id:id, name:StringTools.trim(name), config:config}));
        selected = id;
    }

    public function delete():Void {
        if (!StringTools.startsWith(selected, "saved-")) return;
        saved = saved.filter(profile -> profile.id != selected);
        selected = "fake";
    }

    public function snapshot():ProfileData {
        return {items:saved.map(copyProfile), selected:selected};
    }
}
