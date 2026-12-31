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
