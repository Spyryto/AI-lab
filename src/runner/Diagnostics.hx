package runner;

import runner.Node.Fs;
import runner.Node.Path;
import runner.Node.Process;
import runner.Node.Subprocess;
import runner.Node.SyncResult;
import shared.Protocol.Check;
import shared.Protocol.DiagnosticReport;
import shared.Protocol.TaskConfig;

class Diagnostics {
    public static function check(config:TaskConfig):DiagnosticReport {
        var codex:Check;
        var repository:Check;
        var directoryError:Null<String> = null;
        try {
            TaskRunner.validate(config, false);
        } catch (error:Dynamic) {
            directoryError = Std.string(error);
            config.directory = Path.dirname(Path.resolve(Process.argv[1]));
            try {
                TaskRunner.validate(config, false);
            } catch (validation:Dynamic) {
                return {codex:result("error", Std.string(validation)), repository:result("error", directoryError)};
            }
        }
        try {
            var command = CodexCommand.resolve(config);
            command.arguments(config); // Checks requested flags without starting a session.
            var version = run(command.executable, command.prefix.concat(["--version"]), config.directory);
            if (version.status != 0 || version.stdout == null) throw "Impossibile leggere la versione della CLI.";
            var description = StringTools.trim(version.stdout).substr(0, 100);
            if (config.fake == true) {
                codex = result("ok", "Simulatore offline · " + description);
            } else {
                var login = run(command.executable, command.prefix.concat(["login", "status"]), config.directory);
                codex = login.status == 0 ? result("ok", description + " · credenziali presenti") :
                    result("warn", description + " · autenticazione non verificata");
            }
        } catch (error:Dynamic) {
            codex = result("error", Std.string(error));
        }
        try {
            repository = directoryError != null ? result("error", directoryError) :
                config.fake == true ? result("ok", "Non richiesto dal test offline") : checkRepository(config);
        } catch (_:Dynamic) {
            repository = result("error", "Controllo Git non riuscito");
        }
        return {codex:codex, repository:repository};
    }

    static function checkRepository(config:TaskConfig):Check {
        var root = run("git", ["rev-parse", "--show-toplevel"], config.directory);
        if (root.status != 0 || root.stdout == null) {
            return config.skipGitRepoCheck == true ? result("warn", "Fuori repository: controllo Git escluso esplicitamente") :
                result("error", "Nessun repository Git attendibile (o Git non disponibile)");
        }
        var origin = run("git", ["remote", "get-url", "origin"], config.directory);
        if (origin.status != 0) return result("warn", "Repository locale OK · origin assente");
        // This is a read-only network probe, triggered only by the user's Verify button.
        // Do not display remote URLs or Git errors, which may contain credentials.
        var remote = run("git", ["ls-remote", "--exit-code", "origin", "HEAD"], config.directory);
        return remote.status == 0 ? result("ok", "Git locale e origin raggiungibili") :
            result("warn", "Git locale OK · origin non verificata");
    }

    public static function run(executable:String, args:Array<String>, directory:String):SyncResult {
        var environment:Dynamic = {};
        for (field in Reflect.fields(Process.env)) Reflect.setField(environment, field, Reflect.field(Process.env, field));
        Reflect.setField(environment, "GIT_TERMINAL_PROMPT", "0");
        Reflect.setField(environment, "GCM_INTERACTIVE", "Never");
        return Subprocess.spawnSync(executable, args, {
            cwd:directory, shell:false, windowsHide:true, encoding:"utf8", timeout:8000, env:environment
        });
    }

    static function result(level:String, detail:String):Check return {level:level, detail:detail};
}
