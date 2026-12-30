package runner;

import haxe.Json;
import shared.Protocol.RemoteBranch;
import shared.Protocol.TaskConfig;

class RemoteBranches {
    public static function list(config:TaskConfig):Array<RemoteBranch> {
        TaskRunner.validate(config, false);
        if (config.fake == true) throw "Seleziona un profilo Codex reale.";
        var result = Diagnostics.run("git", ["ls-remote", "--heads", "origin"], config.directory);
        if (result.status != 0 || result.stdout == null) throw "Impossibile leggere i rami di origin.";
        return parse(result.stdout);
    }

    public static function parse(output:String):Array<RemoteBranch> {
        var branches:Array<RemoteBranch> = [];
        for (line in output.split("\n")) {
            var fields = StringTools.trim(line).split("\t");
            if (fields.length != 2 || !validCommit(fields[0]) || !StringTools.startsWith(fields[1], "refs/heads/")) continue;
            var name = fields[1].substr("refs/heads/".length);
            if (validName(name)) branches.push({name:name, commit:fields[0]});
        }
        branches.sort(function(a, b) return Reflect.compare(a.name, b.name));
        return branches;
    }

    public static function validName(name:String):Bool {
        return name != null && ~/^[A-Za-z0-9_][A-Za-z0-9_.\/-]*$/.match(name) &&
            name.indexOf("..") < 0 && name.indexOf("//") < 0 &&
            !StringTools.endsWith(name, "/");
    }

    static function validCommit(commit:String):Bool {
        return ~/^[0-9a-f]{40}$/.match(commit) || ~/^[0-9a-f]{64}$/.match(commit);
    }

    public static function prepare(config:TaskConfig):String {
        config.branchCommit = "";
        if (config.branch == null || config.branch == "") return config.prompt;
        if (!config.cloud || config.fake == true) throw "Il ramo remoto è selezionabile solo in modalità Cloud.";
        if (!validName(config.branch)) throw "Nome ramo non valido.";
        for (branch in list(config)) {
            if (branch.name == config.branch) {
                config.branchCommit = branch.commit;
                return guardPrompt(config.prompt, branch);
            }
        }
        throw "Ramo non trovato su origin: " + config.branch;
    }

    public static function guardPrompt(prompt:String, branch:RemoteBranch):String {
        // Current codex exec --cloud has no branch flag. The agent must verify the
        // selected remote revision before working; this is not a CLI-enforced checkout.
        return "PRECONDIZIONE GIT (AI-lab): il ramo obiettivo è " + Json.stringify(branch.name) +
            ", commit " + branch.commit + ". Prima di modificare file, verifica git rev-parse HEAD. " +
            "Se differisce, prova a recuperare il ramo da origin e portare la copia Cloud esattamente al commit indicato, " +
            "senza modificare il repository remoto. Non lavorare sulla base iniziale se è diversa. " +
            "Se non puoi raggiungere o verificare quel commit, interrompi e spiega il problema. " +
            "Riporta il commit verificato e il ramo obiettivo nel risultato.\n\nINCARICO:\n" + prompt;
    }
}
