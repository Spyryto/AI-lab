import haxe.Json;
import js.Syntax;

class ProfileFixture {
    static function check(ok:Bool, label:String) {
        if (!ok) throw label;
    }

    static function main() {
        var source = Syntax.code("require('node:fs').readFileSync('build/sidebar.js', 'utf8')");
        for (scenario in ["valid", "missingSelection", "unknownSelection", "legacyPrompt"]) {
            run(source, scenario);
        }
    }

    static function run(source:String, scenario:String) {
        var config = {
            directory:"repo", codexPath:"mock-cli", model:"demo", cloud:true,
            environment:"test", skipGitRepoCheck:true, branch:"topic", fake:false,
            prompt:scenario == "legacyPrompt" ? "legacy-text" : ""
        };
        var backup:Dynamic = {items:[{id:"saved-a", name:"Alpha", config:config}]};
        if (scenario != "missingSelection")
            backup.selected = scenario == "unknownSelection" ? "saved-unknown" : "saved-a";

        var fields = new Map<String, Dynamic>();
        var options:Array<Dynamic> = [];
        function field(id:String):Dynamic {
            if (!fields.exists(id)) {
                var node:Dynamic = {
                    value:"", checked:false, textContent:"",
                    setAttribute:function(_, _) {}, addEventListener:function(_, _) {},
                    appendChild:function(_) {}
                };
                if (id == "profile") {
                    // Rebuilding a select removes old options and selects the first new one.
                    var clear = function(_) {
                        options = [];
                        node.value = "";
                    };
                    Syntax.code("Object.defineProperty({0}, 'textContent', { set: {1} })", node, clear);
                    node.appendChild = function(option:Dynamic) {
                        if (options.length == 0) node.value = option.value;
                        options.push(option);
                    };
                }
                fields.set(id, node);
            }
            return fields.get(id);
        }

        function resolved(value:Dynamic):Dynamic {
            return {then:function(callback:Dynamic, _) callback(value)};
        }
        var names = [" Beta ", " Gamma "];
        var window = {
            location:{hash:""}, prompt:function(_, _) return names.shift(), confirm:function(_) return true,
            document:{
                getElementById:field, createElement:function(_):Dynamic return {},
                addEventListener:function(_, callback:Dynamic) callback(null)
            },
            setInterval:function(_, _) return 1, setTimeout:function(_, _) return 2
        };
        var reply:Dynamic->Void = null;
        var branchId:Int = -1;
        var requested = false;
        var disk:Array<Dynamic> = [];
        var local:Array<Dynamic> = [];
        // Clone at the message boundary so subsequent edits cannot rewrite evidence.
        function clone(value:Dynamic):Dynamic return Json.parse(Json.stringify(value));
        var port = {
            onMessage:{addListener:function(callback) reply = callback},
            onDisconnect:{addListener:function(_) {}},
            postMessage:function(request:Dynamic) {
                if (request.kind == "branches") branchId = request.requestId;
                if (request.kind == "load-profiles") requested = true;
                if (request.kind == "save-profiles") disk.push(clone(request.profiles));
            }
        };
        var stored:Dynamic = null;
        var browser = {
            runtime:{connectNative:function(_) return port},
            tabs:{query:function(_) return resolved([])},
            storage:{local:{
                get:function(key:String) return resolved(key == "profiles" ? {profiles:stored} : {}),
                set:function(data:Dynamic) {
                    if (data.profiles != null) local.push(clone(data.profiles));
                    return js.lib.Promise.resolve(true);
                }
            }}
        };
        var context = {window:window, browser:browser, setInterval:function(_, _) return 0};
        // Decode inside the VM: the sidebar checks items instanceof Array.
        var vm:Dynamic = Syntax.code("require('node:vm')");
        vm.createContext(context);
        stored = vm.runInContext("(" + Json.stringify(backup) + ")", context);
        vm.runInContext(source, context);
        var profile = field("profile");
        var prompt = field("prompt");
        function order() return [for (option in options) option.value].join(",");
        function verifyConfig(item:Dynamic) {
            for (key in Reflect.fields(config)) {
                if (key == "prompt") continue;
                var expected = Reflect.field(config, key);
                check(Reflect.field(item, key) == expected, "snapshot " + key);
                if (key != "fake")
                    check((Std.isOfType(expected, Bool) ? field(key).checked : field(key).value) == expected, "DOM " + key);
            }
        }
        var initial = "fake,local,cloud,saved-a";
        check(order() == initial, "order");
        var restored = profile.value;
        reply({kind:"state", locked:false, canCancel:false, task:null, message:""});
        check(requested, "load-profiles");
        reply({kind:"profiles", message:""});
        check(disk.length == 1 && local.length == 1, "migration");
        var migrated = disk[0];
        check(migrated.items.length == 1 && migrated.items[0].id == "saved-a", "backup item");
        check(migrated.selected == restored && local[0].selected == restored, "selection");
        trace(scenario, restored, prompt.value, {
            nativePrompt:migrated.items[0].config.prompt, firefoxPrompt:local[0].items[0].config.prompt
        });
        if (scenario == "missingSelection" || scenario == "unknownSelection") {
            check(restored == "fake" && prompt.value == "Prova", "fallback");
            return;
        }
        check(restored == "saved-a" && prompt.value == "", "restore");
        verifyConfig(migrated.items[0].config);
        verifyConfig(local[0].items[0].config);
        // Observe legacy text independently of the clean snapshot assertions below.
        if (scenario == "legacyPrompt") return;

        function select(id:String) {
            profile.value = id;
            profile.onchange(null);
        }
        select("fake");
        check(prompt.value == "Prova", "fake");
        select("cloud");
        check(prompt.value == "", "real");
        for (key in ["directory", "codexPath", "environment", "model"])
            field(key).value = Reflect.field(config, key);
        field("skipGitRepoCheck").checked = true;
        field("refreshBranches").onclick(null);
        // Use the request id emitted by the sidebar, without contacting a repository.
        reply({kind:"branches", requestId:branchId, message:"", branches:[{name:"topic"}]});
        check(branchId >= 0, "branches");
        field("branch").value = "topic";
        prompt.value = "draft-text";
        prompt.oninput(null);
        field("saveProfile").onclick(null);
        var created:String = profile.value;
        check(StringTools.startsWith(created, "saved-") && order() == initial + "," + created, "save");
        check(options[4].textContent == "Beta", "name");
        verifyConfig(disk[disk.length - 1].items[1].config);
        select("saved-a");
        field("saveProfile").onclick(null);
        check(order() == "fake,local,cloud," + created + ",saved-a" && options[4].textContent == "Gamma", "rename");
        check(profile.value == "saved-a" && disk[disk.length - 1].items[1].name == "Gamma", "rename snapshot");
        field("deleteProfile").onclick(null);
        check(profile.value == "fake" && order() == "fake,local,cloud," + created, "delete");
        var after = disk[disk.length - 1];
        check(after.selected == "fake" && after.items.length == 1 && after.items[0].id == created, "delete snapshot");
        select(created);
        verifyConfig(after.items[0].config);
        check(disk.length == local.length, "snapshot count");
        for (i in 0...disk.length)
            check(Json.stringify(disk[i]) == Json.stringify(local[i]), "storage mismatch");
        for (snapshot in disk.concat(local)) {
            check(Json.stringify(snapshot).indexOf("draft-text") < 0, "draft leaked");
            for (item in (snapshot.items:Array<Dynamic>)) check(item.config.prompt == "", "prompt");
        }
        trace("snapshots", disk.length, local.length);
    }
}
