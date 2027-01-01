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
        if (ChatTarget.conversation(Browser.location.href) != url) {
            respond({status:"changed", reason:"Conversazione cambiata."});
            return;
        }
        if (activeAttempt != null || composer == null || text == null || text == "") {
            respond({status:"blocked", reason:activeAttempt != null ? "Invio già in corso." :
                composer == null ? "Campo di input non rilevato." : "Notifica vuota."});
            return;
        }
        if (!ready(composer, respond)) return;
        var input = composer.input;
        input.focus();
        if (Browser.document.activeElement != input) {
            respond({status:"blocked", reason:"Campo di input non raggiungibile."});
            return;
        }
        // Focus handlers can change the conversation or restore a saved draft.
        if (ChatTarget.conversation(Browser.location.href) != url) {
            respond({status:"changed", reason:"Conversazione cambiata."});
            return;
        }
        if (!ready(composer, respond)) return;
        activeAttempt = message.attempt;
        cancelled = false;
        // insertText triggers the editor input event, unlike assigning its HTML.
        try {
            Browser.document.execCommand("insertText", false, text);
        } catch (_:Dynamic) {
            finish(respond, "uncertain", "Il browser ha rifiutato l'inserimento.");
            return;
        }
        waitForSend(url, text, respond, Date.now().getTime() + 2000, false);
    }

    // Only these two pre-insertion outcomes permit an unattended retry.
    static function ready(composer:ChatComposer, respond:Dynamic->Void):Bool {
        switch (composer.state()) {
            case "idle": return true;
            case "generating": respond({status:"busy", reason:"Chat in elaborazione."});
            case "draft": respond({status:"userDraft", reason:"Bozza presente."});
            default: respond({status:"blocked", reason:"Controlli del composer non riconosciuti."});
        }
        return false;
    }

    static function waitForSend(url:String, text:String, respond:Dynamic->Void, deadline:Float, seen:Bool):Void {
        if (cancelled) {
            finish(respond, "uncertain", "Invio sospeso.");
            return;
        }
        if (ChatTarget.conversation(Browser.location.href) != url) {
            finish(respond, "uncertain", "Conversazione cambiata.");
            return;
        }

        // ProseMirror may be remounted as the composer switches layout.
        // Reacquire the editor, but only click after verifying the exact notification.
        var composer = ChatComposer.find(Browser.document);
        if (composer != null) {
            if (composer.generating()) {
                finish(respond, "uncertain", "Chat in elaborazione.");
                return;
            }
            var draft = composer.draft();
            if (draft == text) {
                seen = true;
                var button = composer.sendButton();
                if (button != null && !button.disabled && button.offsetWidth > 0) {
                    try {
                        button.click();
                        verifyClick(url, respond, Date.now().getTime() + 2000);
                    } catch (_:Dynamic) {
                        finish(respond, "uncertain", "Click non verificabile.");
                    }
                    return;
                }
            } else if (draft != "" || seen) {
                finish(respond, "uncertain", "La bozza è stata modificata.");
                return;
            }
        }

        if (Date.now().getTime() >= deadline) {
            var reason = seen ? "Pulsante di invio non rilevato o disabilitato." : "Il testo non è comparso nel composer.";
            if (composer == null) reason = "Campo di input non rilevato dopo l'inserimento.";
            finish(respond, "uncertain", reason);
            return;
        }
        haxe.Timer.delay(function() waitForSend(url, text, respond, deadline, seen), 50);
    }

    // A cleared composer signals a request, never proof of delivery.
    static function verifyClick(url:String, respond:Dynamic->Void, deadline:Float):Void {
        if (!cancelled && ChatTarget.conversation(Browser.location.href) == url) {
            var composer = ChatComposer.find(Browser.document);
            if (composer != null && composer.draft() == "") {
                finish(respond, "clicked", "");
                return;
            }
            if (Date.now().getTime() < deadline) {
                haxe.Timer.delay(function() verifyClick(url, respond, deadline), 100);
                return;
            }
        }
        finish(respond, "uncertain", "Esito del click non verificabile.");
    }

    static function finish(respond:Dynamic->Void, status:String, reason:String):Void {
        activeAttempt = null;
        respond({status:status, reason:reason});
    }
}
