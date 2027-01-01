# Esperimento 002 — confronto statico

Stesso commit di partenza `0d294b7`; tre sessioni, nessuna distribuzione.
Misure sui commit, non sulle dichiarazioni dell'agente. Valutazione per numero di run; la mappatura delle direttive è nel piano, non usata come criterio di qualità.

| Run | Durata | Righe Main.hx | Δ sorgenti applicativi | Δ test | Asserzioni nel test isolato | Δ chiamate check nella fixture sidebar |
|---|---:|---:|---:|---:|---:|---:|
| 01 | 252 s | 845 | +52 | +119 | 8 | +8 |
| 02 | 227 s | 840 | +39 | +102 | 8 | +8 |
| 03 | 170 s | 855 | +54 | +56 | 8 | +3 |

Baseline Main.hx: 860 righe fisiche. Δ = aggiunte meno eliminazioni dal confronto Git, incluse righe vuote/commenti. Il numero di chiamate check non equivale a copertura. Tutte le varianti hanno aggiunto una breve nota a USAGE.md e conservato il protocollo. Le due più brevi in termini di codice dell'app non sono necessariamente le più corrette.

- **01:** estende Profiles con modello e ProfileSelection (profilo, provenienza Fake). La transizione è esplicita, ma restore e data espongono array/record senza copie; restore non rimuove un eventuale prompt già presente in un backup Firefox. Test di integrazione più ampi.
- **02:** estende Profiles, mantiene current sempre inizializzato, usa copie dei profili in restore e snapshot e rimuove il prompt. Main separa restore, render e applicazione. Fallback a Fake per selected sconosciuto: scelta ragionevole ma da distinguere dalla semantica originaria (il backup Firefox non valido veniva ignorato per la selezione). current e all espongono ancora record interni modificabili.
- **03:** nuovo ProfileCatalog distinto dai predefiniti. Restore e snapshot copiano e rimuovono prompt; list/find ricreano i predefiniti e copiano i profili anche per semplici consultazioni. Regola saved- e scelta dell'ID restano anche in Main. Il nuovo modulo è ben delimitato, ma l'API lascia al chiamante più decisioni (es. save non valida ID o nome e selezione in restore può restare non risolta).

Da verificare su esecuzione reale: suite dei tre commit e fixture identica su baseline e tutte le varianti (configurazione, transizioni, salvataggio/aggiornamento, cancellazione e migrazione; backup malformato come caso separato). Nessun giudizio definitivo prima della verifica. Il compilatore Haxe non è disponibile nell'ambiente locale di revisione. Modellazione, effort e token non osservati; singola esecuzione per variante, nessuna conclusione causale.

Commit: [01](https://github.com/Spyryto/AI-lab/commit/bf3eb28e08563a8cc8cbe255d55550ae6ccf47fb), [02](https://github.com/Spyryto/AI-lab/commit/1aaaacad695a6fd5cb436a6d99fc030034720740), [03](https://github.com/Spyryto/AI-lab/commit/7c2a621078e5f791ddebb68ed6567fa5a5dd796e).
