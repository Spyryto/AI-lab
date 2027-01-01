import extension.Profiles;
import shared.Protocol.ProfileData;

class ProfilesTest {
    public static function backup():ProfileData {
        return {selected:"saved-10", items:[{
            id:"saved-10", name:"Team", config:{
                directory:"repo", prompt:"privato", codexPath:"cli", model:"modello",
                cloud:true, environment:"env", fake:false, skipGitRepoCheck:true, branch:"topic"
            }
        }]};
    }

    public static function run(check:(Bool, String)->Void):Void {
        var profiles = new Profiles();
        function order() return [for (profile in profiles.all()) profile.id].join(",");
        check(order() == "fake,local,cloud" && profiles.current.config.fake &&
            profiles.snapshot().items.length == 0, "predefiniti ordinati ed esclusi dal backup");
        check(profiles.select("local") && !profiles.current.config.cloud && !profiles.deleteCurrent() &&
            !profiles.select("assente") && profiles.current.id == "local", "selezione e protezione predefiniti");
        var data = backup();
        var config = data.items[0].config;
        check(!profiles.save(null, config, 1) && !profiles.save("  ", config, 2) &&
            profiles.current.id == "local", "annullamento e nome vuoto");
        profiles.save("  Team ", config, 10);
        check(profiles.current.id == "saved-10" && profiles.current.name == "Team" &&
            profiles.current.config.prompt == "" && config.prompt == "privato", "creazione senza alterare la bozza");
        profiles.select("cloud");
        profiles.save("Altro", config, 20);
        profiles.select("saved-10");
        config.model = "nuovo";
        profiles.save("Rinomina", config, 30);
        var snapshot = profiles.snapshot();
        check(order() == "fake,local,cloud,saved-20,saved-10" && snapshot.selected == "saved-10" &&
            snapshot.items[0].config.model == "modello" && snapshot.items[1].config.model == "nuovo" &&
            snapshot.items[1].name == "Rinomina", "modifica in coda con ID invariato");
        check(profiles.deleteCurrent() && profiles.current.id == "fake" && order() == "fake,local,cloud,saved-20",
            "eliminazione e ritorno a Fake");
        profiles.restore(data);
        check(profiles.current.config.prompt == "" && profiles.current.config.branch == "topic" &&
            profiles.current.config.skipGitRepoCheck && order() == "fake,local,cloud,saved-10",
            "ripristino sostitutivo senza prompt");
        data.selected = "assente";
        profiles.restore(data);
        check(profiles.current.id == "fake", "selezione mancante nel backup");
    }
}
