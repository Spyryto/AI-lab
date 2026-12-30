import haxe.Json;
import runner.Node.Process;

class FakeCodex {
    static function main():Void {
        if (Process.argv.indexOf("--version") >= 0) {
            Process.stdout.write("fake-codex 0.1\n");
            return;
        }
        if (Process.argv.indexOf("--help") >= 0) {
            Process.stdout.write("codex exec --json --cloud --skip-git-repo-check --env <ID> --model <MODEL> [PROMPT]\n");
            return;
        }
        var prompt = "";
        Process.stdin.setEncoding("utf8").on("data", function(chunk:String) prompt += chunk);
        Process.stdin.on("end", function() execute(prompt));
    }

    static function execute(prompt:String):Void {
        if (prompt == "untrusted") {
            Process.stderr.write("Error: Not inside a trusted directory and --skip-git-repo-check was not specified.\n");
            Process.exitCode = 1;
            return;
        }
        emit({type:"thread.started", thread_id:"fake-thread"});
        emit({type:"turn.started"});
        Process.stderr.write("diagnostic\n");
        if (prompt == "interrupt") {
            haxe.Timer.delay(function() emit({type:"turn.completed"}), 5000);
            return;
        }
        if (prompt == "failure") {
            emit({type:"turn.failed"});
            Process.exitCode = 3;
            return;
        }
        if (prompt == "unknown") return;
        // Split a JSON document across writes to exercise incremental JSONL parsing.
        var line = Json.stringify({type:"item.completed", item:{type:"agent_message", text:"Risultato: " + prompt}});
        Process.stdout.write(line.substr(0, 12));
        haxe.Timer.delay(function() {
            Process.stdout.write(line.substr(12) + "\n");
            // No trailing newline on the final event.
            Process.stdout.write(Json.stringify({type:"turn.completed", usage:{input_tokens:7, output_tokens:3, cached_input_tokens:0}}));
        }, 60);
    }

    static function emit(event:Dynamic):Void {
        Process.stdout.write(Json.stringify(event) + "\n");
    }
}
