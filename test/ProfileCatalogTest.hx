import extension.ProfileCatalog;

class ProfileCatalogTest {
    public static function run(check:(Bool, String)->Void):Void {
        var catalog = new ProfileCatalog();
        function ids() return catalog.list().map(profile -> profile.id).join(",");
        check(ids() == "fake,local,cloud" && catalog.current().config.fake, "ordine e selezione iniziali");
        catalog.select("cloud");
        catalog.delete();
        check(catalog.current().config.cloud && catalog.snapshot().items.length == 0, "predefiniti protetti");
        var config = catalog.current().config;
        config.prompt = "privato";
        config.branch = "feature";
        catalog.save("saved-a", " A ", config);
        check(config.prompt == "privato" && catalog.current().config.prompt == "", "prompt escluso solo dal profilo");
        catalog.save("saved-b", "B", catalog.find("local").config);
        catalog.save("saved-a", " Nuovo ", config);
        check(ids() == "fake,local,cloud,saved-b,saved-a" && catalog.current().name == "Nuovo", "sostituzione in coda");
        var data = catalog.snapshot();
        check(data.items.length == 2 && data.selected == "saved-a" && data.items[1].config.prompt == "", "snapshot");
        var restored = new ProfileCatalog();
        restored.restore(data);
        data.items[1].config.branch = "altro";
        data.items.pop();
        check(restored.current().config.branch == "feature" && catalog.current().config.branch == "feature", "copie indipendenti");
        check(restored.select("missing") == null && restored.current().id == "saved-a", "selezione sconosciuta");
        restored.delete();
        check(restored.current().id == "fake" && restored.find("saved-a") == null && restored.list().length == 4, "eliminazione");
    }
}
