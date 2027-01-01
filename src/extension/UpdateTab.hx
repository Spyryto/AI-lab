package extension;

import extension.Firefox;
import js.Browser;
import js.html.ButtonElement;
import js.lib.Promise;
import shared.Protocol.RequestKind;
import shared.Protocol.Response;
import shared.Protocol.UpdateOffer;

class UpdateTab {
    // The URL contains only a one-use rendezvous name. Reloading, duplicating
    // or restoring the tab cannot replay consent to download.
    public static function open(offer:UpdateOffer, resume:String->Void):Void {
        var name = "update-" + js.Syntax.code("crypto.randomUUID()");
        var timer = 0;
        var waiting = true;
        var owner:Null<Int> = null;
        function accept(port:UpdatePort) {
            if (!waiting || port.name != name || owner == null || port.sender.tab == null ||
                port.sender.tab.windowId != owner) return;
            waiting = false;
            FirefoxRuntime.onConnect.removeListener(accept);
            Browser.window.clearTimeout(timer);
            port.onDisconnect.addListener(function(_) resume("Scheda scollegata. Ripeti il controllo."));
            port.postMessage(offer);
        }
        function failed() {
            if (!waiting) return;
            waiting = false;
            FirefoxRuntime.onConnect.removeListener(accept);
            Browser.window.clearTimeout(timer);
            resume("Scheda non raggiungibile. Ripeti il controllo o usa update.bat.");
        }
        FirefoxRuntime.onConnect.addListener(accept);
        timer = Browser.window.setTimeout(failed, 15000);
        FirefoxWindows.getCurrent().then(function(window) {
            owner = window.id;
            return FirefoxTabs.create({windowId:window.id, url:FirefoxRuntime.getURL("sidebar.html#" + name)});
        }).catchError(function(_) {
            failed();
            return null;
        });
    }

    final status = Browser.document.getElementById("updateStatus");
    final install:ButtonElement = cast Browser.document.getElementById("installUpdate");
    final retry:ButtonElement = cast Browser.document.getElementById("retryWindows");
    final help = Browser.document.getElementById("updateHelp");
    final sidebar:UpdatePort;
    var native:Null<NativePort>;
    var deadline:Float;
    var closing = false;
    var finished = false;

    public function new(name:String) {
        var document = Browser.document;
        document.title = "Aggiornamento AI-lab";
        Browser.window.onbeforeunload = function(event) {
            if (closing && !finished) {
                event.preventDefault();
                return "Installazione in corso";
            }
            return null;
        };
        document.body.className = "updating";
        var section = document.createElement("section");
        for (id in ["updateVersions", "updateStatus", "retryWindows", "installUpdate", "updateHelp"])
            section.appendChild(document.getElementById(id));
        document.body.textContent = "";
        document.body.appendChild(section);
        help.textContent = "Lascia aperti Firefox e questa scheda fino all’esito. Non riaprire la sidebar.";
        show("Connessione alla sidebar…");
        retry.onclick = function(_) inspect();
        install.onclick = function(_) confirm();
        sidebar = FirefoxRuntime.connect({name:name});
        sidebar.onDisconnect.addListener(function(_) {
            if (!closing) fail("Sidebar scollegata prima della conferma.");
        });
        sidebar.onMessage.addListener(prepare);
        FirefoxTabs.getCurrent().then(function(tab) {
            FirefoxTabs.onDetached.addListener(function(id, _) {
                if (id == tab.id && !closing) fail("Scheda spostata in un’altra finestra.");
            });
        }).catchError(fail);
    }

    function prepare(offer:UpdateOffer):Void {
        if (finished || native != null) return;
        Browser.document.getElementById("updateVersions").textContent =
            'Installata ${offer.current} · Disponibile ${offer.available}';
        show("Download e verifica del pacchetto ufficiale…");
        try {
            native = FirefoxRuntime.connectNative("ai_lab_runner");
            native.onDisconnect.addListener(function(_) {
                native = null;
                fail("Connessione nativa persa. Esito non confermato.");
            });
            native.onMessage.addListener(receive);
            native.postMessage({kind:PrepareUpdate, offer:offer});
        } catch (error:Dynamic) {
            fail(error);
        }
    }

    function receive(response:Response):Void {
        if (finished) return;
        switch response.phase {
            case "ready" if (!closing):
                deadline = Date.now().getTime() + 600000;
                inspect();
            case "installed" if (closing):
                finished = true;
                Browser.document.getElementById("updateVersions").textContent = "";
                show(response.message, "ok");
                help.textContent = "Riattiva le automazioni solo manualmente.";
                native.disconnect();
            default: fail(response.message);
        }
    }

    function windowsOpen(excludeCurrent:Bool):Promise<Bool> {
        return FirefoxWindows.getCurrent().then(function(current) {
            return FirefoxWindows.getAll().then(function(windows) {
                if (!windows.map(window -> window.id).contains(current.id)) throw "Finestra non verificabile.";
                return Promise.all([for (window in windows)
                    if (!excludeCurrent || window.id != current.id) SidebarAction.isOpen({windowId:window.id})]);
            });
        }).then(results -> results.contains(true));
    }

    function inspect():Void {
        retry.hidden = true;
        show("Verifica delle finestre Firefox…");
        windowsOpen(true).then(function(blocked) {
            if (finished) return;
            retry.hidden = !blocked;
            install.hidden = blocked;
            if (blocked) show("Chiudi la sidebar AI-lab nelle altre finestre dopo aver terminato i task.", "warn");
            else show("Pacchetto verificato (SHA-256). Conferma entro 10 minuti.", "ok");
        }).catchError(fail);
    }

    function confirm():Void {
        if (finished || closing || install.hidden) return;
        if (Date.now().getTime() >= deadline) {
            fail("Preparazione scaduta. Ripeti il controllo.");
            return;
        }
        closing = true;
        install.hidden = true;
        show("Chiusura della sidebar…");
        // Firefox requires the click stack. No promise or timer before close().
        try {
            SidebarAction.close().then(function(_) return windowsOpen(false)).then(function(blocked) {
                if (finished) return;
                if (blocked) throw "Sidebar ancora aperta. Installazione annullata.";
                show("Installazione in corso…");
                native.postMessage({kind:InstallUpdate});
            }).catchError(fail);
        } catch (error:Dynamic) {
            fail(error);
        }
    }

    function show(message:String, level:String = "active"):Void {
        status.textContent = message;
        status.setAttribute("data-level", level);
    }

    function fail(error:Dynamic):Void {
        if (finished) return;
        finished = true;
        install.hidden = retry.hidden = true;
        show(Std.string(error), "error");
        help.textContent = "Verifica versione, task e lock prima di riprovare. Conserva eventuali backup. "
            + "Con tutte le sidebar chiuse usa update.bat nella cartella attiva. Vedi USAGE.md per il recupero.";
        if (native != null) native.disconnect();
        sidebar.disconnect();
    }
}
