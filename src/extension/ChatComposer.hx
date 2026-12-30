package extension;

import js.html.ButtonElement;
import js.html.HtmlElement;
import js.html.Document;
import js.html.TextAreaElement;

class ChatComposer {
    public final input:HtmlElement;
    public final selector:String;
    public final rootSelector:Null<String>;
    static final VOICE_BUTTON = "button[type='button'][aria-label='Start Voice'], button[type='button'][aria-label='Avvia Voce']";
    final root:Null<HtmlElement>;

    function new(input:HtmlElement, selector:String) {
        this.input = input;
        this.selector = selector;
        // Semantic containers survive changes to the number of intermediate elements.
        var scope = "[data-composer-body]";
        var parent:Null<HtmlElement> = cast input.closest(scope);
        if (parent == null) {
            scope = "[data-composer-footer-responsive]";
            parent = cast input.closest(scope);
        }
        if (parent == null) {
            scope = "5 antenati (fallback)";
            parent = input;
            for (_ in 0...5) {
                if (parent == null) break;
                parent = cast parent.parentElement;
            }
        }
        root = parent == null || parent.tagName == "BODY" || parent.tagName == "HTML" ? null : parent;
        rootSelector = root == null ? null : scope;
    }

    public static function find(document:Document):Null<ChatComposer> {
        var named:HtmlElement = cast document.querySelector("#prompt-textarea");
        if (editable(named)) return new ChatComposer(named, "#prompt-textarea");

        // ProseMirror can also appear in other editors: an ambiguous match is not safe.
        var editors = document.querySelectorAll(".ProseMirror");
        var candidates:Array<ChatComposer> = [];
        for (index in 0...editors.length) {
            var editor:HtmlElement = cast editors.item(index);
            if (editable(editor)) candidates.push(new ChatComposer(editor, ".ProseMirror"));
        }
        if (candidates.length == 1) return candidates[0];
        var recognized = candidates.filter(function(candidate) return candidate.hasControls());
        return recognized.length == 1 ? recognized[0] : null;
    }

    static function editable(element:Null<HtmlElement>):Bool {
        if (element == null || element.offsetWidth == 0 || element.offsetHeight == 0) return false;
        if (element.tagName == "TEXTAREA") {
            var area:TextAreaElement = cast element;
            return !area.disabled && !area.readOnly;
        }
        return element.isContentEditable;
    }

    public function sendButton():Null<ButtonElement> {
        return button("button[type='submit'], button[data-testid='send-button']");
    }

    public function generating():Bool {
        return root != null &&
            root.querySelector("button[type='button'][aria-label='Stop'], [data-testid='stop-button']") != null;
    }

    // Only the input control is inspected, never the existing conversation.
    public function draft():String {
        if (input.tagName == "TEXTAREA") return (cast input:TextAreaElement).value;
        return StringTools.trim(input.textContent);
    }

    public function state():String {
        if (root == null || !hasControls()) return "unknown";
        if (generating()) return "generating";
        if (draft() != "") return "draft";
        if (root.querySelector("button[type='submit']:not([disabled]), button[data-testid='send-button']:not([disabled])") != null)
            return "unknown";
        if (button(VOICE_BUTTON) != null) return "idle";
        // Some layouts show a disabled send button instead of the voice control.
        var disabledSend = button("button[data-testid='send-button']");
        if (disabledSend != null && disabledSend.disabled) return "idle";
        return "unknown";
    }

    // Explicit tuning report: attributes of composer buttons only, no conversation or draft.
    public function tuning():Dynamic {
        var buttons:Array<Dynamic> = [];
        if (root != null) {
            var elements = root.querySelectorAll("button");
            for (index in 0...elements.length) {
                var item:ButtonElement = cast elements.item(index);
                buttons.push({
                    type:item.type,
                    label:item.getAttribute("aria-label"),
                    testId:item.getAttribute("data-testid"),
                    disabled:item.disabled
                });
            }
        }
        return {selector:selector, root:rootSelector, state:state(), buttons:buttons};
    }

    function hasControls():Bool {
        return generating() || sendButton() != null || button(VOICE_BUTTON) != null;
    }

    function button(selector:String):Null<ButtonElement> {
        if (root == null) return null;
        var matches = root.querySelectorAll(selector);
        var candidate:Null<ButtonElement> = null;
        for (index in 0...matches.length) {
            var item:ButtonElement = cast matches.item(index);
            if (item.offsetWidth == 0 || item.offsetHeight == 0) continue;
            if (candidate != null) return null;
            candidate = item;
        }
        return candidate;
    }
}
