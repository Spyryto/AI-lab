# Esperimento 002 — autonomia e dettaglio delle istruzioni

Concluse tre implementazioni dello stesso refactoring della gestione profili (AI-lab 0.1.14, commit base `0d294b7`), più un collaudo indipendente. Nessun merge, rilascio o modifica ai rami di sviluppo.

| Run | Direttiva | Parole del prompt | Tempo | Δ sorgenti | Δ test | Build/suite/fixture comune |
|---|---|---:|---:|---:|---:|---|
| 01 | Guida contestuale, implementazione libera | 311 | 252 s | +52 | +119 | OK |
| 02 | Contratto comune, autonomia | 226 | 227 s | +39 | +102 | OK |
| 03 | Implementazione suggerita (ProfileCatalog e API) | 341 | 170 s | +54 | +56 | OK |

Misure: parole separate da spazi; Δ righe fisiche (aggiunte − eliminazioni). Tutti hanno aggiunto una breve nota di sviluppo. Dettagli nel [confronto statico](static-review.md), [piano e prompt esatti](plan.json) e [risultati per run](results/).

## Verifica indipendente

Haxe 4.3.7, Node v24.22.3: compilazione, suite del progetto, dump delle dipendenze e stessa [fixture Haxe](ProfileFixture.hx) superati su baseline e tutti i run. Il collaudo usa DOM/Firefox/Native Messaging simulati; nessun controllo Firefox reale o del disco utente. [Risultati e comandi](verification.json).

Nel caso legacy di un backup Firefox già contenente testo nel campo prompt, 01 conserva il testo nei messaggi di salvataggio, come la baseline. 02 e 03 lo rimuovono. Nei casi ordinari tutte preservano le configurazioni e non salvano la bozza. Il test legacy osserva una differenza, non la impone come asserzione; il native host reale valida e ripulisce a sua volta i dati.

L'analisi Haxe mostra Main → Profiles sia prima sia in 01/02; per 03 Main → ProfileCatalog → Profiles. Il grafo dei moduli non misura da solo la coesione interna: l'estrazione di uno stato testabile può avvenire senza cambiare quel grafo.

## Conclusione provvisoria

02 è il candidato preferito per chiarezza, autonomia e perimetro del refactor: meno codice applicativo aggiunto, maggiore riduzione di Main.hx (−20), test di integrazione del livello di 01 e sanitizzazione del backup legacy. 03 è la più veloce ma ha meno test di integrazione aggiunti e distribuisce alcune regole fra Main e catalogo. Non scegliere il minor tempo come sinonimo di qualità. 01 è corretta sulle verifiche comuni, ma restore/snapshot sono meno isolati e il backup legacy resta invariato.

Il risultato suggerisce che per refactoring locali con comportamento verificabile è utile specificare il risultato, gli invarianti, i limiti e i test, lasciando libera la struttura. Non è una direttiva definitiva: una sola esecuzione per variante, modello/effort/token non rilevati, Node 24 anziché la versione 22 della CI, nessun collaudo Windows o Firefox reale confermato. Revisione per identificatori di run, ma non blind in senso rigoroso (il revisore aveva preparato le direttive).

Collaudo: task 3706eba3-052f-4fd1-af32-a38f5f09e329, 279 s, thread 6b3807de-89c4-83ed-962a-d0ad4d36f071, commit `0d964b42be0d089de0a4365285247819dab08245`.
