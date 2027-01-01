package runner;

import haxe.Json;
import runner.Node.Process;
import runner.Node.Fs;
import shared.Protocol.TaskStatus;

class Main {
    static function main():Void {
        var args = Process.argv.slice(2);
        try {
            if (args[0] == "install") {
                Install.run(args.slice(1));
                return;
            }
            if (args[0] == "update") {
                if (args.length > 1 && (args.length != 2 || args[1] != "--check")) throw "Uso: update [--check]";
                Updater.run(args[1] == "--check");
                return;
            }
            var runner = new TaskRunner(new TaskStore());
            switch (args[0]) {
                case "native":
                    new NativeHost(runner).listen();
                case "start":
                    if (args.length != 2) throw "Uso: node runner.js start config.json";
                    runner.onChange = function(response) {
                        Process.stdout.write(Json.stringify(response) + "\n");
                        if (response.task != null && response.task.status != TaskStatus.Running) {
                            Process.exitCode = response.task.status == TaskStatus.Succeeded ? 0 : 1;
                        }
                    };
                    Process.on("SIGINT", function() {
                        if (runner.snapshot().canCancel) runner.cancel();
                    });
                    runner.start(Json.parse(Fs.readFileSync(args[1], "utf8")));
                case "status", "result":
                    Process.stdout.write(Json.stringify(runner.snapshot(), null, "  ") + "\n");
                case "acknowledge":
                    if (args[1] != "--confirmed") throw "Verificare Codex, quindi usare acknowledge --confirmed.";
                    runner.acknowledge();
                    Process.stdout.write("Lock rilasciato.\n");
                default:
                    Process.stdout.write("Uso: node runner.js start config.json | status | result | acknowledge --confirmed | update [--check] | install --sidebar-closed [--install-dir DIRECTORY]\n");
            }
        } catch (error:Dynamic) {
            Process.stderr.write(Std.string(error) + "\n");
            Process.exitCode = 1;
        }
    }
}
