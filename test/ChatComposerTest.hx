import extension.ChatComposer;

class ChatComposerTest {
    public static function run(check:(Bool, String)->Void):Void {
        // Minimal DOM fixture using the selectors reported by the Firefox user.
        var editor:Dynamic = makeEditor();
        var voice = makeButton();
        var submit = makeButton();
        var stop = makeButton();
        var idle = true;
        var generating = false;
        var sending = false;
        var container:Dynamic = editor;
        for (_ in 0...5) container = container.parentElement;

        function controls(selector:String):Array<Dynamic> {
            if (selector.indexOf(":not([disabled])") >= 0) return sending ? [submit] : [];
            if (selector.indexOf("[aria-label='Start Voice']") >= 0) return idle ? [voice] : [];
            if (selector.indexOf("[aria-label='Stop']") >= 0) return generating ? [stop] : [];
            if (selector.indexOf("button[type='submit']") >= 0) return sending ? [submit] : [];
            return [];
        }

        container.querySelectorAll = function(selector:String) return nodeList(controls(selector));
        container.querySelector = function(selector:String) return controls(selector)[0];

        var editors:Array<Dynamic> = [editor];
        var document:Dynamic = {
            querySelector:function(selector:String):Dynamic return null,
            querySelectorAll:function(selector:String) return nodeList(selector == ".ProseMirror" ? editors : [])
        };
        var composer = ChatComposer.find(cast document);
        check(composer != null && composer.selector == ".ProseMirror", "composer ProseMirror");
        check(composer.state() == "idle", "Start Voice identifica chat inattiva");
        editor.textContent = "bozza dell'utente";
        check(composer.state() == "draft", "bozza esistente non sovrascritta");
        editor.textContent = "";
        idle = false;
        generating = true;
        check(composer.state() == "generating", "pulsante Stop identifica elaborazione");
        generating = false;
        check(composer.state() == "unknown", "nessun invio con controlli sconosciuti");
        sending = true;
        check(composer.sendButton() == submit, "submit nel contenitore del composer");
        check(composer.state() == "unknown", "submit già abilitato impedisce scrittura");

        editors.push(makeEditor());
        check((cast ChatComposer.find(cast document).input:Dynamic) == editor, "esclusione editor senza controlli");
    }

    static function makeEditor():Dynamic {
        var parent:Dynamic = {
            tagName:"DIV",
            querySelector:function(_:String):Dynamic return null,
            querySelectorAll:function(_:String) return nodeList([])
        };
        for (_ in 0...4) {
            parent = {tagName:"DIV", parentElement:parent};
        }
        return {
            tagName:"DIV", offsetWidth:100, offsetHeight:20,
            textContent:"", isContentEditable:true, parentElement:parent
        };
    }

    static function makeButton():Dynamic {
        return {offsetWidth:30, offsetHeight:30, disabled:false};
    }

    static function nodeList(items:Array<Dynamic>):Dynamic {
        return {length:items.length, item:function(index:Int) return items[index]};
    }
}
