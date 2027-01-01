package extension;

import shared.Protocol.Profile;
import shared.Protocol.ProfileData;
import shared.Protocol.TaskConfig;

class Profiles {
    final builtins = defaults();
    var saved:Array<Profile> = [];
    public var current(default, null):Profile;

    public function new() {
        current = builtins[0];
    }

    public function all():Array<Profile> {
        return builtins.concat(saved);
    }

    public function select(id:String):Bool {
        for (profile in all()) {
            if (profile.id == id) {
                current = profile;
                return true;
            }
        }
        return false;
    }

    public function isCustom():Bool {
        return StringTools.startsWith(current.id, "saved-");
    }

    // Keep optional configuration fields intact without retaining conversation text.
    static function copyProfile(profile:Profile):Profile {
        var config:TaskConfig = Reflect.copy(profile.config);
        config.prompt = "";
        return {id:profile.id, name:profile.name, config:config};
    }

    public function restore(data:ProfileData):Void {
        saved = data.items.map(copyProfile);
        if (!select(data.selected)) select("fake");
    }

    public function snapshot():ProfileData {
        return {items:saved.map(copyProfile), selected:current.id};
    }

    public function save(name:Null<String>, config:TaskConfig, timestamp:Float):Bool {
        if (name == null || StringTools.trim(name) == "") return false;
        var id = isCustom() ? current.id : "saved-" + timestamp;
        // Editing also moves the profile to the end of the list.
        saved = saved.filter(function(profile) return profile.id != id);
        current = copyProfile({id:id, name:StringTools.trim(name), config:config});
        saved.push(current);
        return true;
    }

    public function deleteCurrent():Bool {
        if (!isCustom()) return false;
        saved = saved.filter(function(profile) return profile.id != current.id);
        select("fake");
        return true;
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
