package extension;

import js.Browser;
import js.html.ButtonElement;
import js.html.Element;
import js.html.InputElement;
import js.html.TextAreaElement;
import extension.Firefox.FirefoxRuntime;
import extension.Firefox.NativePort;
import shared.Protocol.Request;
import shared.Protocol.RequestKind;
import shared.Protocol.Response;
import shared.Protocol.TaskStatus;

class Main {
    static var port:Null<NativePort>;

    static function main():Void {
        Browser.document.addEventListener("DOMContentLoaded", function(_) {
            button("connect").onclick = function(_) connect();
            button("start").onclick = function(_) start();
            button("refresh").onclick = function(_) send({kind:RequestKind.Status});
            button("cancel").onclick = function(_) {
                if (Browser.window.confirm("Interrompere il processo Codex locale? Il task Cloud potrebbe continuare.")) {
                    send({kind:RequestKind.Cancel});
                }
            };
            button("acknowledge").onclick = function(_) {
                if (Browser.window.confirm("Hai verificato che Codex non stia più elaborando? Rilasciare il lock non interrompe un task Cloud.")) {
                    send({kind:RequestKind.Acknowledge});
                }
            };
            connect();
        });
    }

    static function connect():Void {
        if (port != null) return;
        try {
            port = FirefoxRuntime.connectNative("ai_lab_runner");
            port.onMessage.addListener(render);
            port.onDisconnect.addListener(disconnected);
            button("connect").disabled = true;
            button("refresh").disabled = false;
            text("connection", "Connessione in corso…");
            send({kind:RequestKind.Status});
        } catch (error:Dynamic) {
            port = null;
            text("connection", "Host non disponibile: " + Std.string(error));
        }
    }

    static function disconnected(previous:NativePort):Void {
        port = null;
        button("connect").disabled = false;
        button("start").disabled = true;
        button("refresh").disabled = true;
        button("cancel").disabled = true;
        button("acknowledge").disabled = true;
        text("connection", previous.error == null ? "Host disconnesso" : previous.error.message);
        text("status", "Stato non aggiornato. Riconnettersi e verificare Codex.");
    }

    static function start():Void {
        button("start").disabled = true;
        text("error", "");
        send({kind:RequestKind.Start, config:{
            directory:input("directory").value,
            prompt:area("prompt").value,
            codexPath:input("codexPath").value,
            model:input("model").value,
            cloud:input("cloud").checked,
            environment:input("environment").value
        }});
    }

    static function send(request:Request):Void {
        if (port == null) return;
        try {
            port.postMessage(request);
        } catch (error:Dynamic) {
            text("error", Std.string(error));
            disconnected(port);
        }
    }

    static function render(response:Response):Void {
        text("connection", "Runner connesso");
        button("start").disabled = response.locked;
        button("cancel").disabled = !response.canCancel;
        text("error", response.message);
        var task = response.task;
        button("acknowledge").disabled = !response.locked || response.canCancel || (task != null && task.status != TaskStatus.Unknown);
        if (task == null) {
            text("status", response.locked ? "Lock attivo: stato sconosciuto" : "Nessun task");
            text("detail", "");
            text("usage", "");
            text("result", "");
            text("stdout", "");
            text("stderr", "");
            return;
        }
        var status = switch (task.status) {
            case TaskStatus.Running: "In corso";
            case TaskStatus.Succeeded: "Completato";
            case TaskStatus.Failed: "Errore";
            case TaskStatus.Interrupted: "Interrotto";
            case TaskStatus.Unknown: "Stato sconosciuto";
        };
        text("status", status + " · " + Std.int(task.durationMs / 1000) + " s");
        text("detail", (task.threadId == null ? "" : "Thread: " + task.threadId + "\n") + task.detail);
        text("usage", task.usage == null ? "Token non disponibili" :
            "Token input: " + (task.usage.input_tokens == null ? "—" : Std.string(task.usage.input_tokens)) +
            " · output: " + (task.usage.output_tokens == null ? "—" : Std.string(task.usage.output_tokens)));
        text("result", task.result);
        text("stdout", task.stdoutTail);
        text("stderr", task.stderrTail);
    }

    static function element(id:String):Element return Browser.document.getElementById(id);
    static function button(id:String):ButtonElement return cast element(id);
    static function input(id:String):InputElement return cast element(id);
    static function area(id:String):TextAreaElement return cast element(id);
    static function text(id:String, value:String):Void element(id).textContent = value;
}
