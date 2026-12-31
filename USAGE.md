# Sintesi degli eventi

Con Node.js 22, importa `summarize` in un modulo nella stessa cartella di `summary.mjs`.

```js
import { summarize } from './summary.mjs';

const result = summarize([
  { id: 'b', type: 'unknown' },
  { id: 'a', type: 'start' },
  { id: 'b', type: 'failure' },
  { id: 'a', type: 'success' },
]);

// [
//   { id: 'a', status: 'succeeded' },
//   { id: 'b', status: 'failed' },
// ]
```

`summarize(events)` accetta un array di oggetti con `id` (stringa non vuota)
e `type` (stringa). Restituisce un nuovo array senza modificare gli eventi.

La funzione associa `start` a `running`, `success` a `succeeded` e `failure`
a `failed`. Ignora tutti gli altri tipi. Per ogni ID, il primo evento
riconosciuto determina la posizione nel risultato e l'ultimo determina lo stato.
Gli ID senza eventi riconosciuti sono esclusi.

## Test

```sh
node --test summary.test.mjs
```
