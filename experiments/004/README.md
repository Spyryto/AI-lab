# 004 — Manutenibilità

Tre implementazioni verificate dell'[esperimento 003](../003/README.md), una stessa evoluzione: mostrare il motivo di blocco di Ricevi incarico senza duplicare le condizioni né cambiare il comportamento esistente. Incarichi di 277 parole ciascuno, stesso modello predefinito richiesto; non conosciamo modello effettivo, effort o token.

## Risultati

| Variante di partenza | Tempo (s) | Haxe produzione +/− | Haxe test +/− | HTML/CSS +/− | Doc +/− | Collaudo |
|---|---:|---:|---:|---:|---:|---|
| [01 — mappa Haxe](https://github.com/Spyryto/AI-lab/commit/124cdb0bf323aa1871729e82bbc4878a0504345a) | 179 | 3/0 | 58/1 | 3/2 | 2/0 | OK |
| [02 — autonomia](https://github.com/Spyryto/AI-lab/commit/1ad0204a506553b411f66424fbb4ac3a0eb07adb) | 208 | 4/1 | 69/1 | 3/2 | 2/0 | OK |
| [03 — autonomia + suggerimento Haxe](https://github.com/Spyryto/AI-lab/commit/f6c5891da19d203f4b8d4837c3e3937c6a1b9f7b) | 203 | 25/19 | 54/1 | 3/2 | 2/0 | OK |

Differenze incrementali rispetto al rispettivo commit 003, non alla baseline comune. Esclusi i log sperimentali (101, 104 e 124 righe). In 02 una riga di commento sostituita: tre righe funzionali aggiunte, come in 01.

## Lettura del codice

- 01/02: la sequenza già condivisa dei blocchi consente di esporre il motivo al punto in cui si calcola `canReceive`, prima delle condizioni dell'automazione. Due righe funzionali nel modulo decisionale, una in Main.
- 03: disponibilità e messaggio erano originariamente calcolati separatamente. La modifica li unifica in una sequenza a stadi, con un solo blocco riusato per polling, ricezione e automazione. Il codice finale è più coeso; la modifica ha toccato 44 righe Haxe contro 3 e 5. Non è un errore funzionale, ma un costo evolutivo osservato.
- Tutte: identica integrazione HTML/CSS (stato accessibile, livelli preesistenti), una sola frase in USAGE.md, test unitari e di integrazione. Nessuna nuova dipendenza o infrastruttura. Le esplorazioni dichiarate usano rg/sed/cat e Haxe per compilare/testare, senza query semantiche del compilatore.
- Preferenza provvisoria: 02, per la struttura compatta e la facilità di estensione. 01 altrettanto adeguata; il costo della mappa preventiva nell'esperimento 003 non è compensato da un vantaggio funzionale osservato in questi due incarichi.

## Verifica indipendente

Haxe 4.3.7, Node v24.22.3. Build, suite offline, controllo diff: superati su tutti i commit. 27 osservazioni della fixture 003 identiche alla baseline; 33 nuove osservazioni della [fixture comune](VerifyReceiveReason.hx) identiche fra varianti (27 blocchi, 6 stati abilitati). Controllati anche HTML/CSS e guardie del gestore Ricevi. Verifica simulata, non rendering Firefox reale o lettore di schermo.

- Regressione SHA-256: `6e8d1b1fa0b25b5bc22ada32f260a4fc5af1b5df994b5b71e6cdcd8a00367aa0`
- Nuovi casi SHA-256: `0d2f8bfca58eeabfa2764b98ee6b275493e6669770f53c73639f56516a3fbd02`
- Verificatore: commit [9047c4b](https://github.com/Spyryto/AI-lab/commit/9047c4bf75881ff23177f5e6b17064715b21ef1e), task `9e3a5642-997a-4589-bd85-81a83a60c139`, thread `6b38e6ad-d8ac-83ed-b4e7-cfb6d7d21044`, 282 s.

## Limiti

Una sola esecuzione per trattamento su un solo requisito evolutivo; l'agente e il codice precedente sono entrambi fonti di variabilità. I tempi includono setup, test e log, non rappresentano consumo di token. Il risultato non dimostra causalmente la superiorità di un prompt o modello. Il tooling Haxe rimane utile quando serve informazione semantica che la ricerca testuale non offre. Nessun merge o rilascio.

[Piano e incarichi](plan.json) · [Run 01](results/run-01.json) · [Run 02](results/run-02.json) · [Run 03](results/run-03.json) · [Evidenza del collaudo](verification.json).
