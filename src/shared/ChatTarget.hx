package shared;

// Bind to both the tab and the conversation, not whichever tab is active.
class ChatTarget {
    public final tabId:Int;
    public final url:String;
    public final title:String;

    public function new(tabId:Int, url:String, title:String) {
        this.tabId = tabId;
        this.url = url;
        this.title = title;
    }

    public static function conversation(url:Null<String>):Null<String> {
        if (url == null) return null;
        var path = url.split("?")[0].split("#")[0];
        var pattern = ~/^https:\/\/chatgpt\.com\/(?:g\/[a-zA-Z0-9_-]+\/)?c\/[a-zA-Z0-9_-]+\/?$/;
        if (!pattern.match(path)) return null;
        return StringTools.endsWith(path, "/") ? path.substr(0, path.length - 1) : path;
    }

    public function matches(tabId:Int, url:Null<String>):Bool {
        return this.tabId == tabId && this.url == conversation(url);
    }
}
