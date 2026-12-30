package runner;

import runner.Node.Fs;
import runner.Node.Path;
import runner.Node.Process;
import runner.Node.Subprocess;
import shared.Protocol.TaskConfig;

class CodexCommand {
    public final executable:String;
    public final prefix:Array<String>;

    public function new(executable:String, prefix:Array<String>) {
        this.executable = executable;
        this.prefix = prefix;
    }

    public static function resolve(config:TaskConfig):CodexCommand {
        var path = StringTools.trim(config.codexPath);
        if (config.fake == true) {
            var packageDirectory = Path.dirname(Path.resolve(Process.argv[1]));
            path = Path.join(packageDirectory, "diagnostics", "fake-codex.js");
            if (!Fs.existsSync(path)) path = Path.join(packageDirectory, "fake-codex.js");
        }
        if (path == "" && Process.platform == "win32") {
            path = findWindowsCodex();
        }
        if (path == "") {
            return new CodexCommand("codex", []);
        }
        path = Path.resolve(path);
        if (!Fs.existsSync(path) || !Fs.statSync(path).isFile()) {
            throw "Codex non trovato: " + path;
        }
        var extension = Path.extname(path).toLowerCase();
        if (extension == ".js" || extension == ".mjs" || extension == ".cjs") {
            return new CodexCommand(Process.execPath, [path]);
        }
        if (Process.platform == "win32" && extension != ".exe") {
            throw "Su Windows indicare codex.exe oppure il file codex.js di npm, non un .bat/.cmd.";
        }
        return new CodexCommand(path, []);
    }

    static function findWindowsCodex():String {
        var candidates = [Path.join(Path.dirname(Process.execPath), "node_modules", "@openai", "codex", "bin", "codex.js")];
        var appData:Null<String> = Reflect.field(Process.env, "APPDATA");
        if (appData != null) {
            candidates.push(Path.join(appData, "npm", "node_modules", "@openai", "codex", "bin", "codex.js"));
        }
        var searchPath:Null<String> = Reflect.field(Process.env, "PATH");
        if (searchPath != null) {
            for (directory in searchPath.split(";")) {
                directory = StringTools.replace(directory, '"', '');
                if (directory != "") {
                    candidates.push(Path.join(directory, "codex.exe"));
                    candidates.push(Path.join(directory, "node_modules", "@openai", "codex", "bin", "codex.js"));
                }
            }
        }
        for (candidate in candidates) {
            if (Fs.existsSync(candidate) && Fs.statSync(candidate).isFile()) return candidate;
        }
        throw "Codex non trovato. Indicare il percorso di codex.js (npm) o codex.exe.";
    }

    public function arguments(config:TaskConfig):Array<String> {
        // Probe the installed CLI without starting a model session. Cloud and model flags vary by version.
        var help = Subprocess.spawnSync(executable, prefix.concat(["exec", "--help"]), {
            cwd:config.directory, shell:false, windowsHide:true, encoding:"utf8", timeout:10000
        });
        if (help.status != 0 || help.error != null || help.stdout == null) {
            throw "Impossibile interrogare codex exec --help. Verificare installazione e percorso.";
        }
        requireFlag(help.stdout, "--json");
        var args = prefix.concat(["exec", "--json"]);
        if (config.cloud) {
            requireFlag(help.stdout, "--cloud");
            args.push("--cloud");
            if (config.environment != "") {
                requireFlag(help.stdout, "--env");
                args = args.concat(["--env", config.environment]);
            }
        } else if (config.environment != "") {
            throw "L'ambiente Cloud richiede l'opzione Cloud.";
        }
        if (config.model != "") {
            requireFlag(help.stdout, "--model");
            args = args.concat(["--model", config.model]);
        }
        if (config.skipGitRepoCheck == true) {
            requireFlag(help.stdout, "--skip-git-repo-check");
            args.push("--skip-git-repo-check");
        }
        // stdin avoids command-line quoting and prevents prompts from becoming CLI options.
        args.push("-");
        return args;
    }

    static function requireFlag(help:String, flag:String):Void {
        var expression = new EReg("(^|[\\s,])" + flag + "([\\s,=<\\[]|$)", "m");
        if (!expression.match(help)) throw "La CLI installata non supporta " + flag;
    }
}
