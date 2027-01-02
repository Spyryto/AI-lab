# AI-lab 0.1.14 — sviluppo

## Windows (Firefox + Node.js 22 + Codex CLI)

1. Estrai l’artifact CI `ai-lab-windows-0.1.14` in una cartella temporanea separata dalla destinazione e da `%USERPROFILE%\.ai-lab`.
2. Termina i task e chiudi la sidebar AI-lab in tutte le finestre. Dalla cartella estratta esegui `install.bat` e conferma con **S**. La destinazione iniziale è `%USERPROFILE%\.ai-lab\install`. Per scegliere una nuova cartella dedicata usa ad esempio `install.bat --install-dir "D:\Tools\AI-lab"`. Le installazioni successive senza argomenti riusano la scelta. Profili, inbox, stato e log restano in `%USERPROFILE%\.ai-lab`.
3. In Firefox apri `about:debugging#/runtime/this-firefox`, scegli **Carica componente aggiuntivo temporaneo** e seleziona il file `extension\manifest.json` indicato dall’installer. Se cambi destinazione, rimuovi prima la vecchia estensione temporanea e carica il nuovo manifest. La vecchia installazione resta sul disco. Usa solo la nuova copia (il vecchio `update.bat` della 0.1.12 viene rinominato in `update.bat.disabled`). Puoi eliminare la cartella estratta.
4. Apri manualmente la sidebar **AI-lab** nella finestra Firefox scelta, seleziona un profilo, premi **Verifica** e poi **Avvia**. Mantieni aperta la sidebar durante l'esecuzione.

## Aggiornamenti Windows

Per passare dalla 0.1.12 o da una build 0.1.13 alla candidata non pubblicata usa l’artifact CI come sopra. A percorso invariato scegli **Ricarica** in Firefox.

Per controllare le release pubblicate usa **Connessioni → Aggiornamenti → Controlla su GitHub** oppure `node runner.js update --check` nella cartella di installazione attiva. Il controllo è manuale e legge solo i metadati pubblici. In assenza di release pubbliche accessibili, con limiti API o errori di rete la verifica fallisce e l’installazione resta invariata.

1. Termina i task. Se lo stato è sconosciuto, verifica in Codex che il task sia terminato e conferma con **Sblocca nuovo avvio**. Chiudi le altre sidebar AI-lab.
2. Solo per una versione più recente, **Scarica e prepara aggiornamento** autorizza il download, sospende le automazioni e apre una scheda dedicata. Prima della conferma puoi annullare chiudendo la scheda.
3. Premi **Installa e chiudi sidebar** entro 10 minuti. Lascia aperti Firefox e la scheda fino all’esito. Solo dopo la conferma di installazione scegli **Ricarica** in `about:debugging#/runtime/this-firefox`, riapri la sidebar e riattiva manualmente le eventuali automazioni.

Se perdi la connessione o chiudi la scheda durante l’installazione, l’esito è incerto. Controlla la versione in `extension\manifest.json` nella cartella attiva. Se manca o resta `install.lock`, conserva le cartelle di backup adiacenti e verifica che non ci siano installer attivi prima del recupero manuale. Se la copia è integra e libera, puoi riprovare con tutte le sidebar chiuse tramite `update.bat` nella cartella attiva (**S** autorizza il download).

Il runner consulta [l’ultima release stabile di Spyryto/AI-lab](https://github.com/Spyryto/AI-lab/releases/latest) tramite l’API GitHub. Accetta tag `vX.Y.Z`, confronta numericamente le tre parti e richiede `ai-lab-windows-X.Y.Z.zip` e il relativo `.zip.sha256`. Verifica SHA-256 prima dell’estrazione. Il checksum protegge dagli errori di integrità, ma chi controlla la release può sostituire entrambi i file. Sono supportati solo ZIP del packager corrente, fino a 16 MiB, con gli stessi percorsi, ordine e formato. Se il formato cambia, usa il pacchetto ufficiale con l’installazione manuale.

L’installer rifiuta un task in esecuzione o un lock `active.json` anche se illeggibile. Verifica prima il task, senza cancellare il lock. Durante l’installazione `install.lock` blocca altri installer e nuovi avvii. Il pacchetto viene preparato in una cartella adiacente e sostituisce solo la directory del programma. Profili, inbox, stato e log restano al loro posto. Se la sostituzione o la registrazione fallisce, l’installer tenta di ripristinare la copia precedente. Se anche il ripristino fallisce, conserva la cartella indicata nell’errore per il recupero manuale.

Se Codex non viene rilevato, in Configurazione indica il percorso assoluto di `codex.js` (installazione npm) o `codex.exe`. Non usare i wrapper `.cmd`/`.bat`. Il runner verifica i flag con `codex exec --help`; il supporto Cloud, modello e ambiente dipende dalla CLI installata. Si usa l'autenticazione e la configurazione della CLI esistente.

La versione temporanea va ricaricata dopo il riavvio di Firefox. Non è firmata. La verifica ChatGPT controlla la chat collegata (altrimenti la tab attiva) e indica il selettore del campo di input (`#prompt-textarea` o `.ProseMirror`) e lo stato dei controlli. Se necessario, ricarica la tab dopo aver installato l’estensione.

## Test senza utilizzare Codex

Seleziona **Fake Codex · offline**, lascia la directory vuota e premi **Avvia**. Con prompt `Prova` dovrai vedere `Completato` e `Risultato: Prova`. Il simulatore incluso nel pacchetto non contatta OpenAI.

## Ricevi incarico

Quando **Ricevi incarico** è disabilitato, sotto il pulsante compare il primo motivo del blocco. Lo stato dell’automazione resta separato.

Pubblica un file UTF-8 `task.json` nella radice del ramo `runner-inbox` di `origin`. Esempio per un profilo Cloud

```json
{
  "id": "lab-017",
  "prompt": "Controlla i test e riassumi i risultati.",
  "model": "",
  "branch": "mvp/runner-firefox"
}
```

I quattro campi sono stringhe obbligatorie. Usa un ID e un prompt non vuoti. Lascia `model` o `branch` a `""` per il default della CLI. Per Codex locale serve `branch` vuoto. Il runner ignora i campi extra.

Connetti il runner, scegli un profilo Codex reale, indica la directory del repository e premi **Ricevi incarico**. La ricezione sostituisce prompt, modello e ramo nella sidebar e mostra l’ID. Controlla il contenuto prima di premere **Avvia**. Solo allora parte Codex. L’ID ricevuto viene registrato in `config.assignmentId` separatamente dall’ID di esecuzione. Modificare il prompt o applicare un profilo rimuove l’ID ricevuto.

Git aggiorna il riferimento locale `origin/runner-inbox` e legge il file direttamente dal commit. HEAD, indice e file di lavoro restano invariati. Se il recupero fallisce, la sidebar conserva i campi precedenti. L’incarico resta sul remoto e può essere ricevuto di nuovo.

### Ricevi automaticamente

Attiva **Ricevi automaticamente** per controllare la stessa inbox ogni 15 secondi mentre la sidebar è aperta e il runner è connesso e inattivo. Il primo controllo avviene dopo 15 secondi. Se una ricezione è ancora in corso, la sidebar salta il controllo. Ricaricare la sidebar, cambiare profilo o directory o perdere la connessione disattiva l’opzione.

Assegna un ID nuovo a ogni incarico. Per ciascuna directory la sidebar ricorda fino al ricaricamento gli ID già importati, anche manualmente. Se hai un incarico da avviare, modifiche manuali o una bozza JSON, la sidebar segnala il nuovo ID e conserva i campi. Per sostituirli, svuota l’eventuale campo JSON e premi **Ricevi incarico**. La sola ricezione richiede sempre **Avvia**.

### Avvia automaticamente

Aggiorna insieme estensione e native host. Con il runner libero e senza bozze, attiva prima **Ricevi automaticamente**, poi **Avvia automaticamente**. Conferma solo se ti fidi di chi può scrivere su `origin/runner-inbox` e autorizzi il consumo di token. La sidebar legge subito l’inbox e salta l’ID presente. Attendi la conferma di attivazione prima di pubblicare un nuovo ID. Se la prima lettura fallisce, verifica il file e riattiva l’opzione.

Solo i controlli periodici successivi possono avviare nuovi incarichi validati. Restano invariati profilo, directory ed eseguibile. Bozze, JSON da importare, invio di notifiche, task attivi e stati incerti bloccano l’avvio. Per un ID segnalato durante una modifica usa i controlli manuali. Dopo uno stato sconosciuto, verifica il task e conferma la sua inattività. Per riattivare l’automazione devi autorizzarla di nuovo.

Il native host registra i tentativi prima di preparare Codex, inclusi quelli manuali con ID inbox. I file in `~/.ai-lab/inbox/` identificano la coppia URL di origin e ID. I cloni con lo stesso URL condividono il registro sullo stesso account locale. Errori e riavvii non cancellano i tentativi. Puoi ripetere un avvio manualmente. Cambiare URL o eliminare il registro può perdere questa protezione.

**Sospendi automazione** e **Interrompi Codex** disattivano anche l’avvio automatico. Puoi lasciare attiva la sola ricezione. L’autorizzazione decade se disattivi la ricezione, ricarichi la sidebar, cambi profilo, directory o eseguibile, oppure perdi la connessione.

## Profili e connessioni

- **Codex locale / Cloud:** indica directory, eventuale eseguibile, modello e ambiente; usa **Salva profilo** per riutilizzare queste impostazioni. I profili sono salvati in `~/.ai-lab/profiles.json`, indipendentemente dalla cartella d'installazione e da Firefox. Al primo avvio viene migrato il backup Firefox, se ancora disponibile. Il prompt non viene salvato nel profilo.
- **Ramo remoto (Cloud):** premi **Aggiorna rami**, seleziona un ramo di origin e avvia. Il runner risolve il commit al momento dell'avvio e richiede a Codex di verificarlo prima di lavorare. La CLI non accetta un flag ramo: il controllo è un'istruzione al modello, non una garanzia del checkout Cloud. Se il commit non è raggiungibile, Codex deve interrompersi. Nessun checkout o worktree locale viene creato. Default della CLI mantiene il comportamento precedente. In modalità locale Codex usa il checkout esistente.
- **Verifica:** controlla la connessione Native Messaging, `codex --version`, `codex exec --help`, `codex login status` (credenziali presenti, non un test del servizio), Git locale e `origin` con una lettura a timeout. Nessuna richiesta a un modello. La verifica ChatGPT riguarda la conversazione collegata, oppure la tab attiva.
- **Consenti directory non Git:** opzione esplicita per `--skip-git-repo-check`, solo se supportata dalla CLI.
- **Importa incarico JSON:** incolla `{"prompt":"…","model":"…","branch":"…"}`. Premi **Importa incarico** per applicare prompt e modello al profilo selezionato, senza avviarlo. Avvia rimane disabilitato finché il campo JSON contiene un incarico non importato. Il modello deve essere supportato dall'account/CLI; stringa vuota = default. ChatGPT può preparare questo JSON senza che l'estensione legga la conversazione.

## Tuning ChatGPT

Se i controlli non vengono riconosciuti, apri **Tuning ChatGPT → Rileva controlli** nella sidebar. Il report contiene selettore del composer, contenitore, stato e attributi dei pulsanti; non contiene conversazione o testo della bozza. Puoi copiarlo per aggiornare l'adattatore senza ispezionare manualmente il DOM.

## Collegare ChatGPT

1. Apri una conversazione esistente, selezionala nell'elenco e premi **Collega / trasferisci**.
2. Attiva **Notifica automaticamente a fine task** se vuoi ricevere il messaggio nella chat; altrimenti usa **Invia notifica** alla conclusione.
3. Avvia il task (per provare, usa Fake Codex).

Cambiare tab o finestra non sposta il collegamento. Se la chat viene chiusa o cambia URL, il runner non invia altrove. Per trasferirlo, aggiorna l'elenco, seleziona la nuova chat e collegala; l'invio automatico torna disattivato. **Nuova chat** apre una tab: avvia la conversazione e collegala esplicitamente. Non viene rilevato automaticamente il limite di lunghezza della chat.

**Sospendi automazione** non interrompe Codex; **Interrompi Codex** arresta il processo locale (Cloud potrebbe continuare). Un invio già effettuato non può essere ritirato. Le notifiche sono solo per task avviati dalla sidebar corrente e conclusi con stato certo; non includono il prompt, il risultato o il contenuto della conversazione. L'autorizzazione e le notifiche pendenti restano valide solo finché la sidebar è aperta.

Se ChatGPT sta elaborando o trova una bozza prima dell'inserimento, la notifica automatica riprova ogni 15 secondi nella stessa conversazione. I controlli sconosciuti richiedono un intervento manuale. Dopo un inserimento o un click incerto, controlla la chat e l'eventuale bozza. La sidebar impedisce il reinvio. Il click con campo svuotato indica solo una richiesta di invio, senza garanzia di consegna.

Finché una notifica è pendente, la ricezione automatica e i nuovi avvii attendono. Puoi ricevere manualmente senza perdere la notifica. Per rinunciare all'invio o chiudere un caso incerto, scegli **Archivia senza inviare** e conferma. La ricezione automatica riprende al controllo successivo se ancora attiva.

## Stato e log

Il runner accetta un solo task per volta e salva i dati in `~/.ai-lab/tasks/<id>/`: `state.json`, `stdout.log`, `stderr.log`. I log possono contenere dati riservati: non pubblicarli. La sidebar mostra solo le code dei log e del risultato. Usa **Copia risultato** per copiare il testo visualizzato. Il completamento richiede un evento terminale riconosciuto; altrimenti lo stato resta sconosciuto. Se la sidebar si chiude, il processo locale può essere interrotto e il task Cloud può continuare. **Sblocca nuovo avvio** è disponibile anche senza lock. Verifica prima in Codex che il task sia inattivo. La conferma viene salvata per quel task, libera l’eventuale lock e consente installazione, aggiornamento e avvio manuale. L’esito resta sconosciuto. Il comando non arresta Codex. Un rifiuto Git noto prima dell’avvio è un errore, non uno stato sconosciuto.

## CLI (facoltativa)

`node runner.js start config.json`, `node runner.js status`, `node runner.js result`.

Esempio `config.json` (tutti i campi richiesti; stringhe vuote = default):

```json
{
  "directory": "C:\\projects\\AI-lab",
  "prompt": "Analizza il repository senza modificarlo",
  "codexPath": "",
  "model": "",
  "cloud": false,
  "environment": ""
}
```

Dopo un'interruzione, solo dopo aver verificato che il task non sia più attivo: `node runner.js acknowledge --confirmed`.

## Sviluppo

`src/extension/SidebarDecisions.hx` calcola disponibilità e messaggi dai dati raccolti da `Main.sidebarDecisions`. Per modificare una regola, verifica le priorità in `test/SidebarDecisionsTest.hx` e il comportamento dei controlli nella simulazione Firefox di `test/SidebarInboxTest.hx`. Ricompila prima dei test perché la simulazione carica il JavaScript della sidebar.

Dalla radice del repo, con Haxe 4.3.7 e Node.js 22: `haxe build.hxml`, `node build/test.js`, `node build/package.js`. Nessun account Codex richiesto per i test.

I test usano cartelle temporanee e simulano la registrazione dell’host. Per la CLI installata esegui i comandi dalla cartella di installazione attiva.

## Distribuzione

La CI carica solo `build/package/` e GitHub lo comprime una volta. Il packager genera separatamente `build/release/ai-lab-windows-0.1.14.zip` e `ai-lab-windows-0.1.14.zip.sha256`. Per verificare lo ZIP della release prima di estrarlo, confronta il primo campo del file SHA-256 con il risultato di `Get-FileHash .\ai-lab-windows-0.1.14.zip -Algorithm SHA256` in PowerShell. Il checksum riguarda esclusivamente lo ZIP della release.

In GitHub Actions, **Prepare draft release** si avvia solo manualmente sul ramo scelto. Dopo build e test Windows crea una bozza per il commit selezionato con tag proposto `v0.1.14` e allega ZIP e checksum. Verifica commit, versione e allegati prima dell’eventuale pubblicazione manuale. Nessuna firma Mozilla e nessun aggiornamento autonomo.
