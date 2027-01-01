package extension;

import shared.Protocol.Profile;
import shared.Protocol.ProfileData;
import shared.Protocol.TaskConfig;

typedef ProfileSelection = {
    var profile:Profile;
    var wasFake:Bool;
}

class Profiles {
    final builtins = defaults();
    var saved:Array<Profile> = [];
    var selected = "fake";

    public function new() {}

    public function all():Array<Profile> {
        return builtins.concat(saved);
    }

    function find(id:String):Null<Profile> {
        for (profile in builtins) if (profile.id == id) return profile;
        for (profile in saved) if (profile.id == id) return profile;
        return null;
    }

    public function current():Null<Profile> {
        return find(selected);
    }

    public function isCustom():Bool {
        return StringTools.startsWith(selected, "saved-");
    }

    public function selectFake():ProfileSelection {
        return select("fake");
    }

    public function select(id:String):Null<ProfileSelection> {
        var profile = find(id);
        if (profile == null) return null;
        var previous = current();
        selected = id;
        return {profile:profile, wasFake:previous != null && previous.config.fake == true};
    }

    public function restore(data:ProfileData):Null<ProfileSelection> {
        saved = data.items;
        return select(data.selected);
    }

    public function data():ProfileData {
        return {items:saved, selected:selected};
    }

    public function save(name:String, config:TaskConfig, timestamp:Float):Null<ProfileSelection> {
        if (name == null || StringTools.trim(name) == "") return null;
        var id = isCustom() ? selected : "saved-" + timestamp;
        var settings = Reflect.copy(config);
        settings.prompt = "";
        // Editing keeps the ID but moves the profile to the end of the list.
        saved = saved.filter(function(profile) return profile.id != id);
        saved.push({id:id, name:StringTools.trim(name), config:settings});
        return select(id);
    }

    public function deleteCurrent():Null<ProfileSelection> {
        if (!isCustom()) return null;
        saved = saved.filter(function(profile) return profile.id != selected);
        return selectFake();
    }

    public static function defaults():Array<Profile> {
        return [
            {id:"fake", name:"Fake Codex · offline", config:config(true, false)},
            {id:"local", name:"Codex locale", config:config(false, false)},
            {id:"cloud", name:"Codex Cloud", config:config(false, true)}
        ];
    }

    static function config(fake:Bool, cloud:Bool):TaskConfig {
        return {directory:"", prompt:"", codexPath:"", model:"", cloud:cloud, environment:"", fake:fake, skipGitRepoCheck:false};
    }
}
