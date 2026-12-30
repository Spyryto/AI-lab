package extension;

import shared.Protocol.Request;
import shared.Protocol.Response;

@:native("browser.runtime")
extern class FirefoxRuntime {
    static function connectNative(name:String):NativePort;
}

extern class NativePort {
    var onMessage:MessageEvent;
    var onDisconnect:DisconnectEvent;
    var error:Null<{message:String}>;
    function postMessage(request:Request):Void;
    function disconnect():Void;
}

extern class MessageEvent {
    function addListener(listener:Response->Void):Void;
}

extern class DisconnectEvent {
    function addListener(listener:NativePort->Void):Void;
}

@:native("browser.storage.local")
extern class FirefoxStorage {
    static function get(key:String):js.lib.Promise<Dynamic>;
    static function set(values:Dynamic):js.lib.Promise<Void>;
}

@:native("browser.tabs")
extern class FirefoxTabs {
    static function query(options:{?active:Bool, ?currentWindow:Bool, ?url:String}):js.lib.Promise<Array<BrowserTab>>;
    static function get(tabId:Int):js.lib.Promise<BrowserTab>;
    static function create(options:{url:String}):js.lib.Promise<BrowserTab>;
    static function sendMessage(tabId:Int, message:Dynamic):js.lib.Promise<Dynamic>;
}

typedef BrowserTab = {
    @:optional var id:Int;
    @:optional var url:String;
    @:optional var title:String;
}

@:native("browser.runtime.onMessage")
extern class FirefoxMessages {
    static function addListener(listener:(Dynamic, Dynamic, Dynamic->Void)->Bool):Void;
}
