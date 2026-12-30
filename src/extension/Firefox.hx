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
