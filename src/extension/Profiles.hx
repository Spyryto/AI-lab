package extension;

import shared.Protocol.TaskConfig;

typedef Profile = {
    var id:String;
    var name:String;
    var config:TaskConfig;
}

class Profiles {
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
