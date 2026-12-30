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
                detail = "Avvia la nuova chat, aggiorna l'elenco e collegala.";
                render();
                return null;
            }, function(_) {
                detail = "Impossibile aprire una nuova chat.";
                render();
                return null;
            });
        };
        button("chatSuspend").onclick = function(_) suspend();
        button("chatSend").onclick = function(_) deliver();
        checkbox().onchange = function(_) {
            enabled = checkbox().checked && target != null;
            detail = enabled ? "Notifica automatica attiva." : "Notifica automatica sospesa.";
            render();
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
            detail = "Impossibile elencare le chat aperte.";
            render();
            return null;
        });
    }

    function bind():Void {
        var index = Std.parseInt(select().value);
        if (index == null || choices[index] == null || sending) return;
        target = choices[index];
        // Transferring a task never silently authorizes sending to a different chat.
        enabled = false;
        detail = "Conversazione collegata. Puoi attivare la notifica automatica.";
        render();
    }

    public function track(id:String):Void {
        notice.track(id);
        if (target != null) detail = "Task seguito nella conversazione collegata.";
        render();
    }

    public function observe(task:TaskState):Void {
        var previous = notice.pending;
        notice.observe(task);
        if (previous == null && notice.pending != null) {
            detail = "Notifica di fine task disponibile.";
            render();
            if (enabled) deliver();
        }
    }

    function suspend():Void {
        onSuspend();
        enabled = false;
        cancelled = true;
        if (sending && sendingTarget != null) {
            FirefoxTabs.sendMessage(sendingTarget.tabId, {kind:"ai-lab-cancel-notice", attempt:attempt}).catchError(function(_) {
                return null;
            });
        }
        detail = sending ? "Sospensione richiesta; un invio già effettuato non è revocabile." : "Notifica automatica sospesa.";
        render();
    }

    public function deliver():Void {
        var destination = target;
        var message = notice.pending;
        if (destination == null || message == null || sending) return;
        sending = true;
        sendingTarget = destination;
        cancelled = false;
        attempt = Date.now().getTime() + "-" + Math.random();
        var currentAttempt = attempt;
        detail = "Verifica conversazione e invio…";
        render();
        FirefoxTabs.get(destination.tabId).then(function(tab) {
            if (cancelled) {
                failed("Invio sospeso.", false);
                return null;
            }
            if (!destination.matches(tab.id, tab.url)) {
                failed("Conversazione cambiata: collega nuovamente la chat.", false);
                return null;
            }
            FirefoxTabs.sendMessage(destination.tabId, {
                kind:"ai-lab-notice", url:destination.url, text:message, attempt:currentAttempt
            }).then(function(response) {
                sending = false;
                sendingTarget = null;
                if (response == null) {
                    failed("Esito dell'invio non verificabile. Nessun nuovo tentativo automatico.", true);
                    return null;
                }
                if (response.status == "clicked") {
                    notice.consume();
                    detail = "Invio richiesto a ChatGPT.";
                } else if (response.status == "draft") {
                    enabled = false;
                    detail = "Invio non effettuato: " + Std.string(response.reason) +
                        " Controlla la chat; se esiste una bozza, inviala manualmente. Altrimenti riprova.";
                } else {
                    enabled = false;
                    detail = "Notifica non inviata: " + Std.string(response.reason);
                }
                render();
                return null;
            }, function(_) {
                failed("Esito non verificabile. Controlla la chat prima di riprovare.", true);
                return null;
            });
            return null;
        }, function(_) {
            failed("Tab non disponibile. Collega un'altra conversazione.", false);
            return null;
        });
    }

    function failed(message:String, uncertain:Bool):Void {
        sending = false;
        sendingTarget = null;
        enabled = false;
        if (uncertain) notice.consume();
        detail = message;
        render();
    }

    function render():Void {
        Browser.document.getElementById("chatTarget").textContent = target == null ? "Nessuna" : target.title + " (tab " + target.tabId + ")";
        Browser.document.getElementById("chatStatus").textContent = detail;
        checkbox().checked = enabled;
        checkbox().disabled = target == null || sending;
        button("chatBind").disabled = choices.length == 0 || sending;
        button("chatSend").disabled = target == null || notice.pending == null || sending;
        button("chatSuspend").disabled = !enabled && !sending && !autoStart;
        button("chatNew").disabled = sending;
        onChange();
    }

    static function button(id:String):ButtonElement return cast Browser.document.getElementById(id);
    static function select():SelectElement return cast Browser.document.getElementById("chatChoice");
    static function checkbox():InputElement return cast Browser.document.getElementById("chatAuto");
}
