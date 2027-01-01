package runner;

// Only the Node APIs used by the runner and build tooling are declared here.
@:jsRequire("node:fs")
extern class Fs {
    static function existsSync(path:String):Bool;
    static function realpathSync(path:String):String;
    static function lstatSync(path:String, ?options:Dynamic):Null<FileStat>;
    static function readdirSync(path:String):Array<String>;
    static function mkdirSync(path:String, options:{recursive:Bool, ?mode:Int}):Void;
    static function mkdtempSync(prefix:String):String;
    static function readFileSync(path:String, encoding:String):String;
    @:overload(function(path:String, data:Buffer):Void {})
    static function writeFileSync(path:String, data:String, ?options:Dynamic):Void;
    static function appendFileSync(path:String, data:String):Void;
    static function renameSync(from:String, to:String):Void;
    static function unlinkSync(path:String):Void;
    static function rmSync(path:String, options:{recursive:Bool, force:Bool}):Void;
    static function copyFileSync(from:String, to:String):Void;
    static function statSync(path:String):FileStat;
}

extern class FileStat {
    var ino:Float;
    var ctimeMs:Float;
    function isDirectory():Bool;
    function isFile():Bool;
}

@:jsRequire("node:path")
extern class Path {
    static function join(parts:haxe.extern.Rest<String>):String;
    static function resolve(parts:haxe.extern.Rest<String>):String;
    static function dirname(path:String):String;
    static function basename(path:String):String;
    static function isAbsolute(path:String):Bool;
    static function relative(from:String, to:String):String;
    static var sep:String;
    static function extname(path:String):String;
}

@:jsRequire("node:os")
extern class Os {
    static function homedir():String;
    static function tmpdir():String;
}

@:jsRequire("node:crypto")
extern class Crypto {
    static function randomUUID():String;
}

@:jsRequire("node:process")
extern class Process {
    static var argv:Array<String>;
    static var execPath:String;
    static var platform:String;
    static var pid:Int;
    static var ppid:Int;
    static var env:Dynamic;
    static var stdin:ReadStream;
    static var stdout:WriteStream;
    static var stderr:WriteStream;
    static var exitCode:Int;
    static function cwd():String;
    static function exit(code:Int):Void;
    static function kill(pid:Int, signal:Int):Bool;
    static function on(event:String, callback:Dynamic):Void;
}

extern class ReadStream {
    function on(event:String, callback:Dynamic):ReadStream;
    function setEncoding(encoding:String):ReadStream;
}

extern class WriteStream {
    function write(data:Dynamic):Bool;
    function end(?data:String):Void;
    function on(event:String, callback:Dynamic):WriteStream;
}

@:jsRequire("node:buffer", "Buffer")
extern class Buffer {
    var length(default, null):Int;
    static function alloc(size:Int):Buffer;
    static function from(data:String, ?encoding:String):Buffer;
    static function concat(buffers:Array<Buffer>):Buffer;
    function readUInt32LE(offset:Int):Int;
    function writeUInt32LE(value:Int, offset:Int):Int;
    function subarray(start:Int, ?end:Int):Buffer;
    function toString(?encoding:String):String;
}

@:jsRequire("node:child_process")
extern class Subprocess {
    static function spawn(executable:String, args:Array<String>, options:SpawnOptions):Child;
    static function spawnSync(executable:String, args:Array<String>, options:Dynamic):SyncResult;
}

typedef SpawnOptions = {
    var cwd:String;
    var shell:Bool;
    var windowsHide:Bool;
    var stdio:Array<String>;
    @:optional var env:Dynamic;
}

extern class Child {
    var stdout:ReadStream;
    var stderr:ReadStream;
    var stdin:WriteStream;
    function on(event:String, callback:Dynamic):Child;
    function kill(?signal:String):Bool;
}

typedef SyncResult = {
    var status:Null<Int>;
    var stdout:Null<String>;
    var stderr:Null<String>;
    @:optional var error:Dynamic;
}
