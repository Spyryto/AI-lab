package extension;

import shared.Protocol.Request;
import shared.Protocol.Response;

@:native("browser.runtime")
extern class FirefoxRuntime {
    static function connect(options:{name:String}):UpdatePort;
    static var onConnect:ConnectEvent;
    static function getURL(path:String):String;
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
    static var onDetached:DetachedEvent;
    static function getCurrent():js.lib.Promise<BrowserTab>;
    static function create(options:{url:String, ?windowId:Int}):js.lib.Promise<BrowserTab>;
    static function sendMessage(tabId:Int, message:Dynamic):js.lib.Promise<Dynamic>;
}

typedef BrowserTab = {
    @:optional var windowId:Int;
    @:optional var id:Int;
    @:optional var url:String;
    @:optional var title:String;
}

@:native("browser.runtime.onMessage")
extern class FirefoxMessages {
    static function addListener(listener:(Dynamic, Dynamic, Dynamic->Void)->Bool):Void;
}

extern class DetachedEvent {
    function addListener(listener:(Int, Dynamic)->Void):Void;
}

extern class ConnectEvent {
    function addListener(listener:UpdatePort->Void):Void;
    function removeListener(listener:UpdatePort->Void):Void;
}

extern class UpdatePort {
    var sender:{?tab:BrowserTab};
    var name:String;
    var onMessage:OfferEvent;
    var onDisconnect:UpdateDisconnect;
    function postMessage(offer:shared.Protocol.UpdateOffer):Void;
    function disconnect():Void;
}

extern class OfferEvent {
    function addListener(listener:shared.Protocol.UpdateOffer->Void):Void;
}

extern class UpdateDisconnect {
    function addListener(listener:UpdatePort->Void):Void;
}

@:native("browser.sidebarAction")
extern class SidebarAction {
    static function isOpen(details:{windowId:Int}):js.lib.Promise<Bool>;
    static function close():js.lib.Promise<Void>;
}

@:native("browser.windows")
extern class FirefoxWindows {
    static function getAll():js.lib.Promise<Array<{id:Int}>>;
    static function getCurrent():js.lib.Promise<{id:Int}>;
}
