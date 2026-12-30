package extension;

import js.Browser;
import extension.Firefox.FirefoxMessages;

class PageProbe {
    static function main():Void {
        FirefoxMessages.addListener(function(message:Dynamic, _:Dynamic, respond:Dynamic->Void):Bool {
            if (Reflect.field(message, "kind") != "ai-lab-ping") return false;
            // Inspect only the existence of an input control, never its text or the conversation.
            var composer = Browser.document.querySelector("#prompt-textarea, textarea[placeholder], [contenteditable='true'][role='textbox']");
            respond({kind:"ai-lab-pong", composerFound:composer != null});
            return false;
        });
    }
}
