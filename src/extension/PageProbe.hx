package extension;

import js.Browser;
import js.html.ButtonElement;
import js.html.Element;
import js.html.HtmlElement;
import js.html.TextAreaElement;
import extension.Firefox.FirefoxMessages;
import shared.ChatTarget;

class PageProbe {
    static var activeAttempt:Null<String>;
    static var cancelled = false;

    static function main():Void {
        FirefoxMessages.addListener(function(message:Dynamic, _:Dynamic, respond:Dynamic->Void):Bool {
            switch (Reflect.field(message, "kind")) {
                case "ai-lab-ping":
                    respond({kind:"ai-lab-pong", composerFound:composer() != null});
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

    static function composer():Null<HtmlElement> {
        return cast Browser.document.querySelector("#prompt-textarea");
    }

    static function sendButton():Null<ButtonElement> {
        return cast Browser.document.querySelector("button[data-testid='send-button']");
    }

    static function generating():Bool {
        return Browser.document.querySelector("[data-testid='stop-button']") != null;
    }

    // Only the input control is inspected, to avoid replacing an existing user draft.
    // The conversation and model responses are never read.
    static function draft(element:Element):String {
        if (element.tagName == "TEXTAREA") return (cast element:TextAreaElement).value;
        return StringTools.trim(element.textContent);
    }

    static function notify(message:Dynamic, respond:Dynamic->Void):Void {
        var input = composer();
        var button = sendButton();
        var url:String = message.url;
        var text:String = message.text;
        if (activeAttempt != null || ChatTarget.conversation(Browser.location.href) != url ||
            input == null || generating() || draft(input) != "" ||
            (button != null && !button.disabled)) {
            respond({status:"blocked", reason:"Chat cambiata, occupata o con una bozza."});
            return;
        }
        if (text == null || text == "") {
            respond({status:"blocked", reason:"Notifica vuota."});
            return;
        }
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
        if (cancelled || ChatTarget.conversation(Browser.location.href) != url || composer() != input ||
            generating() || draft(input) != text) {
            finish(respond, "draft", "Chat o bozza cambiata, oppure invio sospeso.");
            return;
        }
        var button = sendButton();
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
