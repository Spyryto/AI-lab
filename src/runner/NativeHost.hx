package runner;

import haxe.Json;
import runner.Node.Buffer;
import runner.Node.Process;
import shared.Protocol.Request;
import shared.Protocol.RequestKind;
import shared.Protocol.Response;

class NativeHost {
    final runner:TaskRunner;
    final profiles:ProfileStore;
    var pending = Buffer.alloc(0);

    public function new(runner:TaskRunner) {
        this.runner = runner;
        profiles = new ProfileStore(runner.store.root);
    }

    public function listen():Void {
        runner.onChange = send;
        Process.stdin.on("data", receive);
        Process.stdin.on("end", function() {
            // Firefox owns the native process. The CLI may still be running when the port closes.
            runner.onChange = function(_) {};
            if (runner.snapshot().canCancel) runner.cancel();
        });
        Process.stdout.on("error", function(_:Dynamic) {
            runner.onChange = function(_) {};
            if (runner.snapshot().canCancel) runner.cancel();
        });
    }

    function receive(chunk:Buffer):Void {
        pending = Buffer.concat([pending, chunk]);
        while (pending.length >= 4) {
            // Native Messaging uses a four-byte little-endian length on the supported Windows/Linux hosts.
            var length = pending.readUInt32LE(0);
            if (length <= 0 || length > 1024 * 1024) {
                pending = Buffer.alloc(0);
                send(runner.snapshot("Messaggio nativo non valido.", "error"));
                return;
            }
            if (pending.length < length + 4) return;
            var body = pending.subarray(4, length + 4).toString("utf8");
            pending = pending.subarray(length + 4);
            handle(body);
        }
    }

    function handle(body:String):Void {
        try {
            var request:Request = Json.parse(body);
            switch (request.kind) {
                case RequestKind.Status: send(runner.snapshot());
                case RequestKind.Receive:
                    var response = runner.snapshot("", "receive");
                    response.requestId = request.requestId;
                    try {
                        // Another sidebar may have started a task since the last status update.
                        if (response.locked || response.canCancel) throw "Runner occupato o bloccato.";
                        response.assignment = Inbox.receive(request.config);
                    } catch (error:Dynamic) {
                        response.message = Std.string(error);
                    }
                    send(response);
                case RequestKind.Branches:
                    var response = runner.snapshot("", "branches");
                    response.requestId = request.requestId;
                    try {
                        response.branches = RemoteBranches.list(request.config);
                    } catch (error:Dynamic) {
                        response.message = Std.string(error);
                    }
                    send(response);
                case RequestKind.LoadProfiles:
                    var response = runner.snapshot("", "profiles");
                    try {
                        response.profiles = profiles.read();
                    } catch (error:Dynamic) {
                        response.message = "Impossibile leggere profiles.json: " + Std.string(error);
                    }
                    send(response);
                case RequestKind.SaveProfiles:
                    var response = runner.snapshot("", "profiles-saved");
                    try {
                        profiles.write(request.profiles);
                    } catch (error:Dynamic) {
                        response.message = "Impossibile salvare profiles.json: " + Std.string(error);
                    }
                    send(response);
                case RequestKind.Start: runner.start(request.config);
                case RequestKind.Cancel: runner.cancel();
                case RequestKind.Acknowledge: runner.acknowledge();
                case RequestKind.Diagnose:
                    if (runner.snapshot().canCancel) throw "Attendi la conclusione del task per la diagnostica.";
                    var response = runner.snapshot("", "diagnostics");
                    response.requestId = request.requestId;
                    response.diagnostics = Diagnostics.check(request.config);
                    send(response);
                default: throw "Richiesta sconosciuta.";
            }
        } catch (error:Dynamic) {
            try {
                send(runner.snapshot(Std.string(error), "error"));
            } catch (_:Dynamic) {
                send({kind:"error", task:null, message:Std.string(error), locked:true, canCancel:false});
            }
        }
    }

    static function send(response:Response):Void {
        var body = Buffer.from(Json.stringify(response), "utf8");
        if (body.length > 1024 * 1024) throw "Risposta Native Messaging troppo grande.";
        var header = Buffer.alloc(4);
        header.writeUInt32LE(body.length, 0);
        // stdout is reserved for framed messages; never write trace() output here.
        Process.stdout.write(Buffer.concat([header, body]));
    }
}
