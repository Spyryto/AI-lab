# Esperimento 003 — contesto semantico Haxe

Due sessioni sullo stesso sorgente di AI-lab 0.1.14 (`0d294b7`), stesso refactoring della logica di disponibilità e blocco della sidebar.

| | 01: con contesto | 02: controllo |
|---|---:|---:|
| Parole nel prompt | 462 | 269 |
| Tempo implementazione | 278 s | 245 s |
| Δ righe codice applicativo | +109 | +84 |
| Δ righe test | +117 | +113 |
| Main.hx (baseline 860) | 836 | 826 |
| Build / suite / fixture comune | OK | OK |
| Preparazione del contesto, una tantum | 242 s | — |

## Esito

Haxe 4.3.7, Node v24.22.3: compilazione e suite passano anche sulla baseline. La [fixture comune](VerifySidebar.hx) genera 27 osservazioni JSON identiche byte per byte su tutte le revisioni: disponibilità dei comandi e motivi/livelli di blocco, richieste native e stati durante lock, Unknown, conferma, bozze, timeout, automazione e notifica pendente. [Verifica e limiti](verification.json).

Entrambi introducono SidebarDecisions con lo stesso confine architetturale e gli stessi archi aggiuntivi rilevati da Haxe (Main → SidebarDecisions → Protocol). 01 esplicita più risultati e suddivide i motivi in funzioni per fase; 02 concentra più logica nel costruttore e aggiunge meno righe. Non è emerso un vantaggio funzionale dell'una sull'altra nelle verifiche eseguite.

La mappa data alla 01 contiene 193 parole aggiuntive, ricavate dalle dipendenze e dai riferimenti Haxe, senza riassunto manuale né indicazioni progettuali. Il tempo marginale della 01 è 33 s superiore al controllo (+13,5%); includendo il costo una tantum di estrazione, 520 s contro 245 s. Gli autoreport dei comandi mostrano che entrambe hanno letto Main.hx per intero ed esplorato con rg/sed; nessuna delle due riporta ulteriori interrogazioni semantiche di scoperta. Non possiamo dedurre il consumo di token, l'attenzione interna o un rapporto causale.

## Indicazione provvisoria

Non preparare automaticamente una mappa semantica per ogni incarico. Usare il compilatore e il language server ove servano (analisi di dipendenze, riferimenti, refactoring e verifica) e rendere eventuale contesto aggiuntivo mirato alla difficoltà reale. La mappa anticipata non ha mostrato benefici in questo singolo caso. Misurare separatamente il costo di fornirla e quello di riutilizzarla.

Per il prossimo esperimento, sottoporre le implementazioni a una stessa modifica successiva: il maggiore frazionamento della 01 potrebbe rivelarsi utile in manutenzione, oppure no. Non sceglierlo dal solo numero di righe.

Limiti: singola run per trattamento; modello, effort e token non osservati; setup/letture autoreport; Linux/Node 24 anziché la CI Node 22; sequenza deterministica e Firefox/host simulati, non copertura esaustiva. Nessun merge o rilascio.

[Piano](plan.json) · [Dati Haxe](context.json) · [Prompt effettivi](runs.json) · [Confronto statico](static-review.md) · [Risultati](results/).

Collaudo: task f3748b8b-2af8-440b-9c91-6596a339a3fa, 259 s, thread 6b381181-0528-83ed-863e-8950f5180062, commit `0ee0776b54b621a5c39a37ebc5b98bb3b0bd95a9`.

## Estensione 003 bis — suggerimento sul tooling

Una terza sessione sullo stesso sorgente ha ricevuto solo il suggerimento di considerare gli strumenti semantici Haxe al bisogno, senza mappa. 348 parole nel [prompt](followup.json) (inclusa richiesta di metadati del modello). Dopo una disconnessione dello stream Cloud, è stato recuperato il commit `cfac91c`; durata e token del run non disponibili. Build, test e 27 osservazioni della fixture comune coincidono con baseline e run 01/02 (stesso SHA-256), in [verification-bis.json](verification-bis.json).

| | 01: mappa | 02: controllo | 03: suggerimento |
|---|---:|---:|---:|
| Δ app | +109 | +84 | +89 |
| Δ test | +117 | +113 | +80 |
| Main.hx | 836 | 826 | 837 |
| Verifica comune | OK | OK | OK |

Il run 03 ha dichiarato sufficiente la ricerca testuale; non ha riportato query semantiche di esplorazione. Ha separato SidebarDecision, con disponibilità calcolate separatamente dalla catena dei motivi, pur preservando il comportamento verificato. Il suggerimento non ha quindi indotto l'uso dei tool in questo caso, né dimostrato un vantaggio misurabile. Nessun modello/effort effettivo è osservabile (valori null); non attribuire le differenze al modello. [Evidenza recuperata](results/run-03.json).

Verifica bis: task 2470bdb1-2f78-42e3-832f-344a0f389802, 159 s, thread 6b38e1b4-6968-83ed-bd3c-aee577ed9071, commit `6e3dc723285d75f18a248034e960732dddf54123`. Il prossimo confronto usa le tre implementazioni come basi distinte, con identico incarico di manutenzione.
