package extension;

import js.Browser;
import js.html.Element;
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
        var inserted = Browser.document.execCommand("insertText", false, text);
        if (!inserted) {
            finish(respond, "draft", "Inserimento non verificato.");
            return;
        }
        waitForSend(input, url, text, respond, 20);
    }

    static function waitForSend(input:Element, url:String, text:String, respond:Dynamic->Void, remaining:Int):Void {
        var composer = ChatComposer.find(Browser.document);
        if (cancelled || ChatTarget.conversation(Browser.location.href) != url || composer == null ||
            composer.input != input || composer.generating() || composer.draft() != text) {
            finish(respond, "draft", "Chat o bozza cambiata, oppure invio sospeso.");
            return;
        }
        var button = composer.sendButton();
        if (button != null && !button.disabled && button.offsetWidth > 0) {
            button.click();
            finish(respond, "clicked", "");
            return;
        }
        if (remaining == 0) {
            finish(respond, "draft", "Pulsante di invio non rilevato.");
            return;
        }
        haxe.Timer.delay(function() waitForSend(input, url, text, respond, remaining - 1), 50);
    }

    static function finish(respond:Dynamic->Void, status:String, reason:String):Void {
        activeAttempt = null;
        respond({status:status, reason:reason});
    }
}
