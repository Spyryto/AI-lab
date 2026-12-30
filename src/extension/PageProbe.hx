package extension;

import js.Browser;
import extension.Firefox.FirefoxMessages;
import shared.ChatTarget;

class PageProbe {
    static var activeAttempt:Null<String>;
    static var cancelled = false;

    static function main():Void {
        FirefoxMessages.addListener(function(message:Dynamic, _:Dynamic, respond:Dynamic->Void):Bool {
            switch (Reflect.field(message, "kind")) {
                case "ai-lab-ping":
                    var composer = ChatComposer.find(Browser.document);
                    respond({
                        kind:"ai-lab-pong",
                        composerFound:composer != null,
                        selector:composer == null ? null : composer.selector,
                        state:composer == null ? "unknown" : composer.state(),
                        tuning:message.tuning == true && composer != null ? composer.tuning() : null
                    });
                case "ai-lab-cancel-notice":
                    if (message.attempt == activeAttempt) cancelled = true;
                    respond({kind:"ai-lab-cancelled"});
                case "ai-lab-notice":
                    notify(message, respond);
                    return true;
                default:
            }
            return false;
        });
    }

    static function notify(message:Dynamic, respond:Dynamic->Void):Void {
        var composer = ChatComposer.find(Browser.document);
        var url:String = message.url;
        var text:String = message.text;
        var reason = if (activeAttempt != null) "Invio già in corso."
            else if (ChatTarget.conversation(Browser.location.href) != url) "Conversazione cambiata."
            else if (composer == null) "Campo di input non rilevato."
            else switch (composer.state()) {
                case "idle": null;
                case "generating": "Chat in elaborazione.";
                case "draft": "Bozza già presente.";
                default: "Controlli del composer non riconosciuti.";
            };
        if (reason != null) {
            respond({status:"blocked", reason:reason});
            return;
        }
        if (text == null || text == "") {
            respond({status:"blocked", reason:"Notifica vuota."});
            return;
        }
        var input = composer.input;
        activeAttempt = message.attempt;
        cancelled = false;
        input.focus();
        if (Browser.document.activeElement != input) {
            finish(respond, "blocked", "Campo di input non raggiungibile.");
            return;
        }
        // insertText triggers the editor input event, unlike assigning its HTML.
        try {
            Browser.document.execCommand("insertText", false, text);
        } catch (_:Dynamic) {
            finish(respond, "draft", "Il browser ha rifiutato l'inserimento.");
            return;
        }
        waitForSend(url, text, respond, Date.now().getTime() + 2000, false);
    }

    static function waitForSend(url:String, text:String, respond:Dynamic->Void, deadline:Float, seen:Bool):Void {
        if (cancelled) {
            finish(respond, "draft", "Invio sospeso.");
            return;
        }
        if (ChatTarget.conversation(Browser.location.href) != url) {
            finish(respond, "draft", "Conversazione cambiata.");
            return;
        }

        // ProseMirror may be remounted as the composer switches layout.
        // Reacquire the editor, but only click after verifying the exact notification.
        var composer = ChatComposer.find(Browser.document);
        if (composer != null) {
            if (composer.generating()) {
                finish(respond, "draft", "Chat in elaborazione.");
                return;
            }
            var draft = composer.draft();
            if (draft == text) {
                seen = true;
                var button = composer.sendButton();
                if (button != null && !button.disabled && button.offsetWidth > 0) {
                    button.click();
                    finish(respond, "clicked", "");
                    return;
                }
            } else if (draft != "" || seen) {
                finish(respond, "draft", "La bozza è stata modificata.");
                return;
            }
        }

        if (Date.now().getTime() >= deadline) {
            var reason = seen ? "Pulsante di invio non rilevato o disabilitato." : "Il testo non è comparso nel composer.";
            if (composer == null) reason = "Campo di input non rilevato dopo l'inserimento.";
            finish(respond, "draft", reason);
            return;
        }
        haxe.Timer.delay(function() waitForSend(url, text, respond, deadline, seen), 50);
    }

    static function finish(respond:Dynamic->Void, status:String, reason:String):Void {
        activeAttempt = null;
        respond({status:status, reason:reason});
    }
}
