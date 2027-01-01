package extension;

import js.Browser;
import js.html.ButtonElement;
import js.html.InputElement;
import js.html.SelectElement;
import extension.Firefox.FirefoxTabs;
import shared.ChatTarget;
import shared.CompletionNotice;
import shared.Protocol.TaskState;

class ChatLink {
    public var target(default, null):Null<ChatTarget>;
    final notice = new CompletionNotice();
    var choices:Array<ChatTarget> = [];
    var enabled = false;
    var sending = false;
    var retryTimer:Null<Int>;
    var diagnostic:Null<String>;
    var level = "idle";
    public var pending(get, never):Bool;
    function get_pending():Bool return notice.pending != null;
    var attempt = "";
    var cancelled = false;
    public var onChange:Void->Void = function() {};
    public var onSuspend:Void->Void = function() {};
    var autoStart = false;

    public function setAutoStart(value:Bool):Void {
        autoStart = value;
        render();
    }
    public var busy(get, never):Bool;
    function get_busy():Bool return sending;
    var sendingTarget:Null<ChatTarget>;
    var detail = "Nessuna conversazione collegata.";

    public function new() {
        button("chatList").onclick = function(_) refresh();
        button("chatBind").onclick = function(_) bind();
        button("chatNew").onclick = function(_) {
            suspend();
            FirefoxTabs.create({url:"https://chatgpt.com/"}).then(function(_) {
                show("Avvia la nuova chat, aggiorna l'elenco e collegala.", "idle");
                return null;
            }, function(_) {
                show("Impossibile aprire una nuova chat.", "error");
                return null;
            });
        };
        button("chatSuspend").onclick = function(_) suspend();
        button("chatSend").onclick = function(_) deliver();
        button("chatDismiss").onclick = function(_) {
            if (!pending || sending || !Browser.window.confirm("Scartare la notifica pendente senza altri invii?")) return;
            stopRetry();
            notice.consume();
            diagnostic = null;
            show("Notifica archiviata senza altri invii.", "idle");
        };
        checkbox().onchange = function(_) {
            enabled = checkbox().checked && target != null;
            stopRetry();
            if (enabled && pending) deliver();
            else show(enabled ? "Notifica automatica attiva." : "Notifica automatica sospesa.", "idle");
        };
        select().onchange = function(_) render();
        refresh();
        render();
    }

    public function refresh():Void {
        FirefoxTabs.query({url:"https://chatgpt.com/*"}).then(function(tabs) {
            choices = [];
            select().textContent = "";
            for (tab in tabs) {
                var url = ChatTarget.conversation(tab.url);
                if (url == null || tab.id == null) continue;
                var title = tab.title == null ? url : tab.title;
                var choice = new ChatTarget(tab.id, url, title);
                choices.push(choice);
                var option = Browser.document.createOptionElement();
                option.value = Std.string(choices.length - 1);
                option.textContent = title + " (tab " + tab.id + ")";
                select().appendChild(option);
                if (target != null && target.matches(tab.id, tab.url)) option.selected = true;
            }
            render();
            return null;
        }, function(_) {
            show("Impossibile elencare le chat aperte.", "error");
            return null;
        });
    }

    function bind():Void {
        var index = Std.parseInt(select().value);
        if (index == null || choices[index] == null || sending) return;
        stopRetry();
        target = choices[index];
        // Transferring a task never silently authorizes sending to a different chat.
        enabled = false;
        show("Conversazione collegata. Invio automatico disattivato.", "ok");
    }

    public function track(id:String):Void {
        notice.track(id);
        if (target != null) show("Task in corso.", "active");
    }

    public function observe(task:TaskState):Void {
        var previous = notice.pending;
        notice.observe(task);
        if (previous == null && notice.pending != null) {
            if (enabled) deliver();
            else show(target == null ? "Collega una conversazione per inviare." : "Invio manuale disponibile.", "warn");
        }
    }

    public function suspend():Void {
        stopRetry();
        onSuspend();
        enabled = false;
        cancelled = true;
        if (sending && sendingTarget != null) {
            FirefoxTabs.sendMessage(sendingTarget.tabId, {kind:"ai-lab-cancel-notice", attempt:attempt}).catchError(function(_) {
                return null;
            });
        }
        show(sending ? "Sospensione richiesta. Un invio già effettuato non è revocabile." : "Automazione sospesa.", "idle");
    }

    public function deliver():Void {
        var destination = target;
        var message = notice.pending;
        if (destination == null || message == null || sending || diagnostic != null) return;
        stopRetry();
        sending = true;
        sendingTarget = destination;
        cancelled = false;
        attempt = Date.now().getTime() + "-" + Math.random();
        var currentAttempt = attempt;
        show("Verifica conversazione e invio…", "active");
        FirefoxTabs.get(destination.tabId).then(function(tab) {
            if (cancelled) {
                complete("suspended", "Invio sospeso.");
                return null;
            }
            if (!destination.matches(tab.id, tab.url)) {
                complete("changed", "Conversazione cambiata.");
                return null;
            }
            FirefoxTabs.sendMessage(destination.tabId, {
                kind:"ai-lab-notice", url:destination.url, text:message, attempt:currentAttempt
            }).then(function(response) {
                if (response == null) complete("uncertain", "Risposta assente.");
                else complete(response.status, response.reason);
                return null;
            }, function(_) {
                complete("uncertain", "Risposta non ricevuta.");
                return null;
            });
            return null;
        }, function(_) {
            complete("changed", "Tab non disponibile.");
            return null;
        });
    }

    function complete(status:String, reason:String):Void {
        var destination = sendingTarget;
        sending = false;
        sendingTarget = null;
        switch (status) {
            case "clicked":
                notice.consume();
                show("Invio richiesto a ChatGPT. Consegna non verificata.", "active");
            case "busy", "userDraft":
                if (enabled && !cancelled) {
                    retryTimer = Browser.window.setTimeout(function() {
                        retryTimer = null;
                        if (enabled && target == destination && !cancelled) deliver();
                    }, 15000);
                    show(reason + " Nuovo tentativo tra 15 s.", "warn");
                } else show(reason + " Invio automatico disattivato.", "warn");
            case "changed":
                enabled = false;
                target = null;
                show(reason + " Ricollega la chat.", "warn");
            case "suspended", "blocked":
                show(reason + " Riprova manualmente.", "warn");
            default:
                // Keep the slot occupied even across suspension, refresh or rebinding.
                diagnostic = (reason == null ? "Esito incerto." : reason) +
                    " Controlla la chat e l’eventuale bozza, poi archivia. Nessun reinvio.";
                render();
        }
    }

    function stopRetry():Void {
        if (retryTimer != null) Browser.window.clearTimeout(retryTimer);
        retryTimer = null;
    }

    function show(message:String, state:String):Void {
        detail = message;
        level = state;
        render();
    }

    function render():Void {
        Browser.document.getElementById("chatTarget").textContent = target == null ? "Nessuna" : target.title + " (tab " + target.tabId + ")";
        var status = Browser.document.getElementById("chatStatus");
        var message = diagnostic != null ? diagnostic : pending && !sending ? "Notifica in attesa. " + detail : detail;
        if (status.textContent != message) status.textContent = message;
        status.setAttribute("data-level", diagnostic != null ? "error" : pending && !sending ? "warn" : level);
        button("chatDismiss").hidden = !pending || sending;
        checkbox().checked = enabled;
        checkbox().disabled = target == null || sending || diagnostic != null;
        button("chatBind").disabled = choices.length == 0 || sending;
        button("chatSend").disabled = target == null || !pending || sending || diagnostic != null;
        button("chatSuspend").disabled = !enabled && !sending && !autoStart;
        button("chatNew").disabled = sending;
        onChange();
    }

    static function button(id:String):ButtonElement return cast Browser.document.getElementById(id);
    static function select():SelectElement return cast Browser.document.getElementById("chatChoice");
    static function checkbox():InputElement return cast Browser.document.getElementById("chatAuto");
}
