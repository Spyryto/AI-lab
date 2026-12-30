# AI-lab 0.1.9 — sviluppo

## Windows (Firefox + Node.js 22 + Codex CLI)

1. Scarica `ai-lab-windows-0.1.9` dagli artifact della CI e scompatta lo ZIP in una cartella stabile.
2. Esegui `install.bat`. Registra il native host per l'utente Windows corrente, senza privilegi amministrativi. Se sposti la cartella, riesegui l'installer.
3. In Firefox apri `about:debugging#/runtime/this-firefox`, scegli **Carica componente aggiuntivo temporaneo** e seleziona `extension/manifest.json`.
4. Apri la sidebar **AI-lab**, seleziona un profilo, premi **Verifica** e poi **Avvia**. Mantieni aperta la sidebar durante l'esecuzione.

Per aggiornare: chiudi la sidebar, scompatta il nuovo pacchetto in una cartella stabile, riesegui `install.bat` e ricarica l'estensione da `about:debugging`.

Se Codex non viene rilevato, in Configurazione indica il percorso assoluto di `codex.js` (installazione npm) o `codex.exe`. Non usare i wrapper `.cmd`/`.bat`. Il runner verifica i flag con `codex exec --help`; il supporto Cloud, modello e ambiente dipende dalla CLI installata. Si usa l'autenticazione e la configurazione della CLI esistente.

La versione temporanea va ricaricata dopo il riavvio di Firefox. Non è firmata. La verifica ChatGPT controlla la chat collegata (altrimenti la tab attiva) e indica il selettore del campo di input (`#prompt-textarea` o `.ProseMirror`) e lo stato dei controlli. Se necessario, ricarica la tab dopo aver installato l’estensione.

## Test senza utilizzare Codex

Seleziona **Fake Codex · offline**, lascia la directory vuota e premi **Avvia**. Con prompt `Prova` dovrai vedere `Completato` e `Risultato: Prova`. Il simulatore incluso nel pacchetto non contatta OpenAI.

## Ricevi incarico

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

Solo i controlli periodici successivi possono avviare nuovi incarichi validati. Restano invariati profilo, directory ed eseguibile. Bozze, JSON da importare, invio di notifiche, task attivi e stati incerti bloccano l’avvio. Per un ID segnalato durante una modifica usa i controlli manuali. Dopo uno stato sconosciuto, verifica il processo e completa un avvio manuale prima di riattivare l’automazione.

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

**Sospendi automazione** non interrompe Codex; **Interrompi Codex** arresta il processo locale (Cloud potrebbe continuare). Un invio già effettuato non può essere ritirato. Le notifiche sono solo per task avviati dalla sidebar corrente e conclusi con stato certo; non includono il prompt, il risultato o il contenuto della conversazione. Se il campo contiene una bozza, la chat sta generando o lo stato dei controlli non è riconosciuto, l'invio è bloccato. Se il pulsante d'invio non è riconosciuto o l'inserimento non riesce, la sidebar mostra la causa. Controlla la bozza prima di inviare manualmente o riprovare. Il click non garantisce la consegna. L'autorizzazione automatica non sopravvive alla chiusura della sidebar.

## Stato e log

Il runner accetta un solo task per volta e salva i dati in `~/.ai-lab/tasks/<id>/`: `state.json`, `stdout.log`, `stderr.log`. I log possono contenere dati riservati: non pubblicarli. La sidebar mostra solo le code dei log e del risultato. Usa **Copia risultato** per copiare il testo visualizzato. Il completamento richiede un evento terminale riconosciuto; altrimenti lo stato resta sconosciuto. Se la sidebar si chiude, il processo locale può essere interrotto e il task Cloud può continuare. Se lo stato è sconosciuto, **Sblocca nuovo avvio** libera il lock solo dopo la tua conferma che il task precedente non è attivo: non arresta Codex. Un rifiuto Git noto prima dell’avvio è un errore, non uno stato sconosciuto.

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

Dalla radice del repo, con Haxe 4.3.7 e Node.js 22: `haxe build.hxml`, `node build/test.js`, `node build/package.js`. Nessun account Codex richiesto per i test.

## Aggiornamenti

La versione di sviluppo è temporanea e non firmata. L'aggiornamento automatico Firefox richiederà un XPI firmato da Mozilla e un canale stabile di pubblicazione; il native host necessita di un aggiornamento separato. Per ora usa il pacchetto della CI, mantendo i profili nel percorso utente.
