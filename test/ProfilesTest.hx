import extension.Profiles;
import shared.Protocol.TaskConfig;

class ProfilesTest {
    public static function run(check:(Bool, String)->Void):Void {
        var profiles = new Profiles();
        function order():String {
            return [for (profile in profiles.all()) profile.id].join(",");
        }
        check(order() == "fake,local,cloud" && profiles.current().config.fake &&
            profiles.data().items.length == 0, "predefiniti ordinati ed esclusi dal backup");
        check(profiles.deleteCurrent() == null && profiles.select("unknown") == null &&
            profiles.data().selected == "fake", "selezione inesistente e protezione dei predefiniti");
        var cloud = profiles.select("cloud");
        check(cloud.wasFake && cloud.profile.config.cloud, "passaggio da Fake a Cloud");
        var config:TaskConfig = {
            directory:"repo", prompt:"bozza", codexPath:"cli", model:"model", cloud:true,
            environment:"env", fake:false, skipGitRepoCheck:true, branch:"topic"
        };
        check(profiles.save("  ", config, 1) == null && profiles.data().selected == "cloud",
            "nome vuoto ignorato");
        var created = profiles.save("  Primo  ", config, 1).profile;
        check(created.id == "saved-1" && created.name == "Primo" && created.config.prompt == "" &&
            config.prompt == "bozza" && profiles.isCustom(), "creazione senza alterare la bozza");
        profiles.select("local");
        profiles.save("Secondo", profiles.current().config, 2);
        profiles.select("saved-1");
        var snapshot = profiles.data();
        var restored = new Profiles();
        var restoredConfig = restored.restore(snapshot).profile.config;
        check(restored.current().id == "saved-1" && restoredConfig.branch == "topic" &&
            restoredConfig.directory == "repo" && restoredConfig.model == "model" &&
            restoredConfig.codexPath == "cli" && restoredConfig.environment == "env" &&
            restoredConfig.skipGitRepoCheck && restoredConfig.cloud, "ripristino configurazione e selezione");
        config.model = "updated";
        profiles.save("Modificato", config, 3);
        check(order() == "fake,local,cloud,saved-2,saved-1" && profiles.data().selected == "saved-1" &&
            profiles.current().config.model == "updated" && snapshot.items[0].name == "Primo",
            "modifica in coda con ID invariato e backup precedente intatto");
        check(profiles.deleteCurrent().profile.config.fake && profiles.data().selected == "fake" &&
            order() == "fake,local,cloud,saved-2", "eliminazione del solo profilo attivo e ritorno a Fake");
    }
}
