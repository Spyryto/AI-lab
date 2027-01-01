import runner.Node.Fs;
import extension.ChatComposer;

class ChatComposerTest {
    public static function run(check:(Bool, String)->Void):Void {
        // Minimal DOM fixture using the selectors reported by the Firefox user.
        var editor:Dynamic = makeEditor();
        var voice = makeButton();
        var submit = makeButton();
        var stop = makeButton();
        var voiceLabel = "Avvia Voce";
        var idle = true;
        var generating = false;
        var sending = false;
        var container:Dynamic = editor;
        for (_ in 0...5) container = container.parentElement;
        // The semantic body is supplied by the markup, not by a fixed depth.
        editor.closest = function(selector:String):Dynamic return selector == "[data-composer-body]" ? container : null;

        function controls(selector:String):Array<Dynamic> {
            if (selector == "button") return [voice];
            if (selector.indexOf(":not([disabled])") >= 0) return sending ? [submit] : [];
            if (selector.indexOf("[aria-label='" + voiceLabel + "']") >= 0) return idle ? [voice] : [];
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
        check(composer.rootSelector == "[data-composer-body]", "contenitore semantico");
        check(composer.state() == "idle", "Avvia Voce identifica chat inattiva");
        var report:Dynamic = composer.tuning();
        check(report.buttons.length == 1 && report.buttons[0].label == "Avvia Voce", "report tuning attributi pulsante");
        voiceLabel = "Start Voice";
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

        // Exercise the actual content script separately from the sidebar fixture.
        var listener:Dynamic = null;
        var location = {href:"https://chatgpt.com/c/test"};
        var context = {
            window:{document:document, location:location},
            browser:{runtime:{onMessage:{addListener:function(callback) listener = callback}}}
        };
        var source = Fs.readFileSync("build/page-probe.js", "utf8");
        js.Syntax.code("require('node:vm').runInNewContext({0}, {1})", source, context);
        var writes = 0;
        var clicks = 0;
        var failClick = false;
        editor.focus = function() document.activeElement = editor;
        document.execCommand = function(_, _, text:String) {
            writes++;
            sending = true;
            editor.textContent = text;
            return true;
        };
        (cast submit:Dynamic).click = function() {
            clicks++;
            if (failClick) throw "click";
            editor.textContent = "";
            sending = false;
        };
        function notify():String {
            var result:String = null;
            listener({kind:"ai-lab-notice", attempt:"test", text:"avviso", url:"https://chatgpt.com/c/test"},
                null, function(response:Dynamic) result = response.status);
            return result;
        }
        sending = false;
        generating = true;
        check(notify() == "busy" && writes == 0, "nessun inserimento durante generazione");
        generating = false;
        idle = true;
        editor.textContent = "  ";
        check(notify() == "userDraft" && writes == 0 && editor.textContent == "  ", "preservati anche gli spazi");
        editor.textContent = "";
        check(notify() == "clicked" && writes == 1 && clicks == 1, "un click dopo la liberazione");
        failClick = true;
        check(notify() == "uncertain" && clicks == 2 && editor.textContent == "avviso", "click incerto dopo inserimento");
        location.href += "2";
        check(notify() == "changed" && writes == 2, "URL ricontrollato dalla pagina");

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
            textContent:"", isContentEditable:true, parentElement:parent,
            closest:function(_:String):Dynamic return null
        };
    }

    static function makeButton():Dynamic {
        return {
            offsetWidth:30, offsetHeight:30, disabled:false, type:"button",
            getAttribute:function(name:String):Null<String> return name == "aria-label" ? "Avvia Voce" : null
        };
    }

    static function nodeList(items:Array<Dynamic>):Dynamic {
        return {length:items.length, item:function(index:Int) return items[index]};
    }
}
