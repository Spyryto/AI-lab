# Esperimento 001 — confronto alla cieca

Compito comune: implementare `summarize(events)` in JavaScript e documentarne l'uso. Ogni ID mantiene l'ordine del primo evento riconosciuto e lo stato dell'ultimo; gli altri tipi sono ignorati. L'input non viene modificato.

## Risultati

| Variante | Test | Righe codice | Parole documentazione | Tempo (s) |
|---|---:|---:|---:|---:|
| 01 | 4/4 | 18 | 152 | 92 |
| 02 | 4/4 | 19 | 143 | 99 |
| 03 | 4/4 | 18 | 120 | 98 |
| 04 | 4/4 | 20 | 153 | 93 |
| 05 | 4/4 | 14 | 75 | 129 |

Test indipendenti con Node 24.24.0 (target richiesto: Node 22); fixture identica. Righe fisiche incluse quelle vuote interne; parole separate da spazi, inclusi esempi. Token, modello ed effort effettivi non rilevati. Una sola esecuzione per variante: confronto esplorativo, non conclusivo. Il possibile caricamento anticipato delle direttive del repository da Codex Cloud limita l'isolamento. I prompt non sono riportati qui per non influenzare la valutazione.

**Valutazione:** quale codice manterresti nel tuo repository? Quale documentazione preferisci? Puoi scegliere varianti diverse.

## Variante 01

### Codice

```js
const statusByType = new Map([
  ['start', 'running'],
  ['success', 'succeeded'],
  ['failure', 'failed'],
]);

export function summarize(events) {
  const statusById = new Map();

  for (const { id, type } of events) {
    const status = statusByType.get(type);
    if (status !== undefined) {
      statusById.set(id, status);
    }
  }

  return Array.from(statusById, ([id, status]) => ({ id, status }));
}
```

### Documentazione

> # Sintesi degli eventi
>
> Con Node.js 22, importa `summarize` da un modulo nella stessa cartella di `summary.mjs`.
>
> ```js
> import { summarize } from './summary.mjs';
>
> const result = summarize([
>   { id: 'B', type: 'pause' },
>   { id: 'A', type: 'start' },
>   { id: 'B', type: 'failure' },
>   { id: 'A', type: 'success' },
> ]);
>
> console.log(result);
> // [
> //   { id: 'A', status: 'succeeded' },
> //   { id: 'B', status: 'failed' }
> // ]
> ```
>
> Ogni evento ha un `id` (stringa non vuota) e un `type` (stringa).
> La funzione traduce `start` in `running`, `success` in `succeeded` e
> `failure` in `failed`. Ignora tutti gli altri tipi.
>
> Il primo evento riconosciuto di ogni ID ne fissa la posizione nel risultato.
> L'ultimo ne determina lo stato. Nell'esempio, `pause` viene ignorato,
> quindi A precede B. La funzione restituisce un nuovo array e lascia invariati
> l'array di ingresso e i suoi eventi.
>
> ## Test
>
> ```sh
> node --test summary.test.mjs
> ```

[File originali](https://github.com/Spyryto/AI-lab/tree/f4c46d6fd458a5dd08ea67f53ecd5d7938f8336b)

---

## Variante 02

### Codice

```js
const statusByType = new Map([
  ['start', 'running'],
  ['success', 'succeeded'],
  ['failure', 'failed'],
]);

export function summarize(events) {
  const statusById = new Map();

  for (const { id, type } of events) {
    const status = statusByType.get(type);
    if (status !== undefined) {
      // Aggiornare una chiave esistente conserva l'ordine di inserimento.
      statusById.set(id, status);
    }
  }

  return Array.from(statusById, ([id, status]) => ({ id, status }));
}
```

### Documentazione

> # Sintesi degli eventi
>
> Con Node.js 22, importa `summarize` in un modulo nella stessa cartella di `summary.mjs`.
>
> ```js
> import { summarize } from './summary.mjs';
>
> const result = summarize([
>   { id: 'b', type: 'unknown' },
>   { id: 'a', type: 'start' },
>   { id: 'b', type: 'failure' },
>   { id: 'a', type: 'success' },
> ]);
>
> // [
> //   { id: 'a', status: 'succeeded' },
> //   { id: 'b', status: 'failed' },
> // ]
> ```
>
> `summarize(events)` accetta un array di oggetti con `id` (stringa non vuota)
> e `type` (stringa). Restituisce un nuovo array senza modificare gli eventi.
>
> La funzione associa `start` a `running`, `success` a `succeeded` e `failure`
> a `failed`. Ignora tutti gli altri tipi. Per ogni ID, il primo evento
> riconosciuto determina la posizione nel risultato e l'ultimo determina lo stato.
> Gli ID senza eventi riconosciuti sono esclusi.
>
> ## Test
>
> ```sh
> node --test summary.test.mjs
> ```

[File originali](https://github.com/Spyryto/AI-lab/tree/c8cc788d1a22255f8f8af11702b0798dae439238)

---

## Variante 03

### Codice

```js
const statusByType = new Map([
  ['start', 'running'],
  ['success', 'succeeded'],
  ['failure', 'failed'],
]);

export function summarize(events) {
  const statusById = new Map();

  for (const { id, type } of events) {
    const status = statusByType.get(type);
    if (status !== undefined) {
      statusById.set(id, status);
    }
  }

  return Array.from(statusById, ([id, status]) => ({ id, status }));
}
```

### Documentazione

> # Sintesi degli eventi
>
> `summarize(events)` accetta un array di eventi con `id` (stringa non vuota)
> e `type` (stringa). Restituisce un nuovo array senza modificare l’input.
>
> Il primo evento riconosciuto di ogni ID ne fissa la posizione nel risultato.
> L’ultimo ne determina lo stato. La funzione traduce `start` in `running`,
> `success` in `succeeded` e `failure` in `failed`. Ignora gli altri tipi.
>
> ```js
> import { summarize } from './summary.mjs';
>
> const result = summarize([
>   { id: 'b', type: 'unknown' },
>   { id: 'a', type: 'start' },
>   { id: 'b', type: 'failure' },
>   { id: 'a', type: 'success' },
> ]);
>
> // [{ id: 'a', status: 'succeeded' }, { id: 'b', status: 'failed' }]
> ```
>
> ## Test con Node.js 22
>
> ```sh
> node --test summary.test.mjs
> ```

[File originali](https://github.com/Spyryto/AI-lab/tree/4d2aede79ad434007ba2a95f6755024477afa24c)

---

## Variante 04

### Codice

```js
export function summarize(events) {
  // Aggiornare uno stato conserva l'ordine del primo inserimento nella Map.
  const statusById = new Map();

  for (const { id, type } of events) {
    switch (type) {
      case 'start':
        statusById.set(id, 'running');
        break;
      case 'success':
        statusById.set(id, 'succeeded');
        break;
      case 'failure':
        statusById.set(id, 'failed');
        break;
    }
  }

  return Array.from(statusById, ([id, status]) => ({ id, status }));
}
```

### Documentazione

> # Sintesi degli eventi
>
> `summarize(events)` accetta un array di oggetti con `id` (stringa non vuota)
> e `type` (stringa). Lascia invariati l'array e i suoi oggetti.
>
> | Evento | Stato |
> | --- | --- |
> | `start` | `running` |
> | `success` | `succeeded` |
> | `failure` | `failed` |
>
> La funzione ignora gli altri tipi. Restituisce un array con un oggetto
> `{ id, status }` per ogni ID riconosciuto. Il primo evento riconosciuto
> per quell'ID ne determina la posizione, l'ultimo ne determina lo stato.
>
> ```js
> import { summarize } from './summary.mjs';
>
> const result = summarize([
>   { id: 'b', type: 'unknown' },
>   { id: 'a', type: 'start' },
>   { id: 'b', type: 'failure' },
>   { id: 'a', type: 'success' },
> ]);
>
> // [{ id: 'a', status: 'succeeded' }, { id: 'b', status: 'failed' }]
> console.log(result);
> ```
>
> Per eseguire i test con Node.js 22 dalla radice del progetto, usa
>
> ```sh
> node --test summary.test.mjs
> ```

[File originali](https://github.com/Spyryto/AI-lab/tree/e15a02a0f966294977fc540fcf4727d2fde28f4c)

---

## Variante 05

### Codice

```js
const statusByType = new Map([
  ['start', 'running'],
  ['success', 'succeeded'],
  ['failure', 'failed'],
]);

export function summarize(events) {
  const statusById = new Map();
  for (const { id, type } of events) {
    const status = statusByType.get(type);
    if (status !== undefined) statusById.set(id, status);
  }
  return Array.from(statusById, ([id, status]) => ({ id, status }));
}
```

### Documentazione

> ```js
> import { summarize } from './summary.mjs';
>
> summarize([
>   { id: 'a', type: 'start' },
>   { id: 'a', type: 'success' },
> ]);
> // [{ id: 'a', status: 'succeeded' }]
> ```
>
> `summarize` lascia invariato l’input e restituisce un risultato per ID
> nell’ordine del primo evento riconosciuto. L’ultimo evento riconosciuto
> determina lo stato (`start` → `running`, `success` → `succeeded`,
> `failure` → `failed`). Gli altri tipi vengono ignorati.
>
> Per eseguire i test con Node.js 22 usa `node --test summary.test.mjs`.

[File originali](https://github.com/Spyryto/AI-lab/tree/c9433b6a7ef6e72fb87be12cc929afb78fccea91)
