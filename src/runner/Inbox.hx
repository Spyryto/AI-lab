package runner;

import haxe.Json;
import shared.Protocol.Assignment;
import shared.Protocol.TaskConfig;

class Inbox {
    public static function originKey(directory:String):String {
        var result = Diagnostics.run("git", ["remote", "get-url", "origin"], directory);
        if (result.status != 0 || result.stdout == null) throw "Origin non disponibile.";
        // Keep credentials out of messages and filenames.
        var url = ~/^(https?:\/\/)[^\/]*@/i.replace(StringTools.trim(result.stdout), "$1");
        if (url == "") throw "Origin vuoto.";
        return haxe.crypto.Sha256.encode(url);
    }

    public static function receive(config:TaskConfig):Assignment {
        TaskRunner.validate(config, false);
        if (config.fake == true) throw "Seleziona un profilo Codex reale.";
        // Limit the fetch to one tracking ref, even with custom origin mappings.
        var ref = "refs/remotes/origin/runner-inbox";
        var fetch = Diagnostics.run("git", [
            "fetch", "--no-tags", "--no-recurse-submodules", "--no-write-fetch-head",
            "--refmap=", "origin", "refs/heads/runner-inbox:" + ref
        ], config.directory);
        if (fetch.status != 0) throw "Recupero di origin/runner-inbox fallito. Controlla ramo e accesso a origin.";
        var file = Diagnostics.run("git", ["cat-file", "blob", ref + ":task.json"], config.directory);
        if (file.status != 0 || file.stdout == null) throw "task.json assente o illeggibile su origin/runner-inbox.";
        return parse(file.stdout, config.cloud);
    }

    public static function parse(source:String, cloud:Bool):Assignment {
        var data:Dynamic;
        try {
            data = Json.parse(source);
        } catch (_:Dynamic) {
            throw "task.json non contiene JSON valido.";
        }
        for (field in ["id", "prompt", "model", "branch"]) {
            if (data == null || !Std.isOfType(Reflect.field(data, field), String))
                throw "task.json richiede una stringa per " + field + ".";
        }
        var task:Assignment = data;
        if (StringTools.trim(task.id) == "" || task.id.length > 256 || ~/[\r\n]/.match(task.id))
            throw "ID incarico non valido.";
        if (StringTools.trim(task.prompt) == "" || task.prompt.length > 100000) throw "Prompt vuoto o troppo lungo.";
        if (~/^\s*-|[\r\n\x00]/.match(task.model) || task.model.length > 256) throw "Modello non valido.";
        if (task.branch != "") {
            if (!cloud) throw "Seleziona un profilo Cloud per importare il ramo.";
            if (!RemoteBranches.validName(task.branch) || task.branch.length > 1024) throw "Nome ramo non valido.";
        }
        return {id:task.id, prompt:task.prompt, model:task.model, branch:task.branch};
    }
}
