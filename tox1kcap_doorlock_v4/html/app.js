const app = document.getElementById('app');
const doorList = document.getElementById('doorList');
const emptyState = document.getElementById('emptyState');
const modalBackdrop = document.getElementById('modalBackdrop');
const selectionBanner = document.getElementById('selectionBanner');
const gamePrompt = document.getElementById('gamePrompt');
const confirmBackdrop = document.getElementById('confirmBackdrop');

let doors = {};
let modalMode = 'add';
let editingId = null;
let selectedDoor = null;
let pendingDeleteId = null;

function nuiPost(name, data = {}) {
  return fetch(`https://${GetParentResourceName()}/${name}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json; charset=UTF-8' },
    body: JSON.stringify(data)
  }).then(response => response.json()).catch(() => ({ ok: false, error: 'NUI connection error.' }));
}

function escapeHtml(value) {
  return String(value ?? '').replace(/[&<>"']/g, char => ({
    '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;'
  }[char]));
}

function parseRules(text) {
  const rules = [];
  const seen = new Set();
  for (const chunk of String(text || '').split(',')) {
    const entry = chunk.trim();
    if (!entry) continue;
    const parts = entry.split(':');
    const name = (parts[0] || '').trim().toLowerCase().replace(/[^a-z0-9_-]/g, '').slice(0, 32);
    if (!name || seen.has(name)) continue;
    const rawGrade = parts.length > 1 ? Number(parts[1]) : 0;
    if (parts.length > 1 && (!Number.isFinite(rawGrade) || rawGrade < 0)) continue;
    seen.add(name);
    rules.push({ name, grade: Math.min(100, Math.floor(rawGrade || 0)) });
    if (rules.length >= 20) break;
  }
  return rules;
}

function rulesToText(rules) {
  if (!Array.isArray(rules)) return '';
  return rules.map(rule => `${rule.name}:${Number(rule.grade) || 0}`).join(', ');
}

function accessMarkup(door) {
  const rules = Array.isArray(door.jobs) ? door.jobs : [];
  if (!rules.length) return '<span class="access-tag public">PUBLIC ACCESS</span>';
  return rules.map(rule => `<span class="access-tag">${escapeHtml(rule.name)} <b>G${Number(rule.grade) || 0}</b></span>`).join('');
}

function render() {
  const all = Object.entries(doors || {});
  const locked = all.filter(([, door]) => !!door.locked).length;
  document.getElementById('totalCount').textContent = all.length;
  document.getElementById('lockedCount').textContent = locked;
  document.getElementById('unlockedCount').textContent = all.length - locked;

  const term = document.getElementById('searchInput').value.trim().toLowerCase();
  const status = document.getElementById('statusFilter').value;
  const filtered = all.filter(([id, door]) => {
    const searchable = `${door.name || ''} ${id} ${rulesToText(door.jobs)}`.toLowerCase();
    if (term && !searchable.includes(term)) return false;
    if (status === 'locked' && !door.locked) return false;
    if (status === 'unlocked' && door.locked) return false;
    return true;
  }).sort((a, b) => String(a[1].name || '').localeCompare(String(b[1].name || '')));

  document.getElementById('listCount').textContent = filtered.length;
  doorList.innerHTML = '';
  emptyState.classList.toggle('hidden', filtered.length !== 0);

  for (const [id, door] of filtered) {
    const isLocked = !!door.locked;
    const row = document.createElement('article');
    row.className = 'door-row';
    row.innerHTML = `
      <div class="door-main">
        <div class="door-icon ${isLocked ? 'locked' : 'unlocked'}">${isLocked ? '🔒' : '🔓'}</div>
        <div class="door-title"><strong>${escapeHtml(door.name || 'Unnamed Door')}</strong><small>MODEL ${Number(door.model) || 0} <span>·</span> ID ${escapeHtml(id)}</small></div>
      </div>
      <span class="status-pill ${isLocked ? 'locked' : 'unlocked'}"><i></i>${isLocked ? 'LOCKED' : 'UNLOCKED'}</span>
      <div class="access-tags">${accessMarkup(door)}</div>
      <div class="row-actions">
        <button class="action-btn state-btn ${isLocked ? 'unlock-action' : 'lock-action'}" data-action="toggle" data-id="${escapeHtml(id)}" title="${isLocked ? 'Unlock door' : 'Lock door'}">${isLocked ? '🔓' : '🔒'}</button>
        <button class="action-btn" data-action="edit" data-id="${escapeHtml(id)}" title="Edit door">✎</button>
        <button class="action-btn delete-btn" data-action="delete" data-id="${escapeHtml(id)}" title="Delete door">×</button>
      </div>`;
    doorList.appendChild(row);
  }
}

function showModalError(message) {
  const element = document.getElementById('modalError');
  element.textContent = message;
  element.classList.remove('hidden');
}

function openModal(mode, id = null) {
  modalMode = mode;
  editingId = id;
  document.getElementById('modalError').classList.add('hidden');
  document.getElementById('selectedInfo').classList.toggle('hidden', mode !== 'add');

  if (mode === 'add') {
    document.getElementById('modalTitle').textContent = 'Προσθήκη πόρτας';
    document.getElementById('doorName').value = '';
    document.getElementById('jobRules').value = '';
    document.getElementById('doorDistance').value = '2.0';
    document.getElementById('saveModal').innerHTML = 'ΑΠΟΘΗΚΕΥΣΗ <span>→</span>';
  } else {
    const door = doors[id];
    if (!door) return;
    document.getElementById('modalTitle').textContent = 'Επεξεργασία πόρτας';
    document.getElementById('doorName').value = door.name || '';
    document.getElementById('jobRules').value = rulesToText(door.jobs);
    document.getElementById('doorDistance').value = Number(door.distance || 2).toFixed(1);
    document.getElementById('saveModal').innerHTML = 'ΑΠΟΘΗΚΕΥΣΗ ΑΛΛΑΓΩΝ <span>→</span>';
  }
  modalBackdrop.classList.remove('hidden');
  document.getElementById('doorName').focus();
}

function closeModal() {
  modalBackdrop.classList.add('hidden');
  selectedDoor = null;
}

function openDeleteConfirm(id) {
  if (!doors[id]) return;
  pendingDeleteId = id;
  document.getElementById('confirmText').textContent = `Η πόρτα «${doors[id].name || id}» θα αφαιρεθεί οριστικά.`;
  confirmBackdrop.classList.remove('hidden');
}

function closeDeleteConfirm() {
  confirmBackdrop.classList.add('hidden');
  pendingDeleteId = null;
}

function toast(message, kind = 'info') {
  const element = document.createElement('div');
  element.className = `toast ${kind}`;
  element.textContent = message;
  document.getElementById('toastArea').appendChild(element);
  window.setTimeout(() => element.remove(), 3500);
}

async function saveModal() {
  const name = document.getElementById('doorName').value.trim();
  const jobsText = document.getElementById('jobRules').value;
  const distance = Number(document.getElementById('doorDistance').value);
  if (!name) return showModalError('Συμπλήρωσε όνομα για την πόρτα.');
  if (!Number.isFinite(distance) || distance < 1 || distance > 5) return showModalError('Η απόσταση πρέπει να είναι από 1 έως 5 μέτρα.');
  if (jobsText.trim() && parseRules(jobsText).length === 0) return showModalError('Δεν βρέθηκε έγκυρο job. Παράδειγμα: police:0, ambulance:2');

  const payload = { name, jobs: parseRules(jobsText), distance };
  let result;
  if (modalMode === 'add') {
    if (!selectedDoor) return showModalError('Δεν έχει επιλεγεί πόρτα. Κάνε ξανά στόχευση.');
    result = await nuiPost('createDoor', payload);
  } else {
    payload.id = editingId;
    result = await nuiPost('updateDoor', payload);
  }

  if (!result.ok) return showModalError(result.error || 'Η ενέργεια δεν ολοκληρώθηκε.');
  closeModal();
}

function closeAdmin() {
  nuiPost('close');
  app.classList.add('hidden');
}

document.getElementById('closeBtn').addEventListener('click', closeAdmin);
document.getElementById('addBtn').addEventListener('click', async () => {
  app.classList.add('hidden');
  selectionBanner.classList.remove('hidden');
  const result = await nuiPost('startSelection');
  if (!result.ok) {
    selectionBanner.classList.add('hidden');
    app.classList.remove('hidden');
    toast('Δεν ξεκίνησε η επιλογή πόρτας.', 'error');
  }
});
document.getElementById('searchInput').addEventListener('input', render);
document.getElementById('statusFilter').addEventListener('change', render);
document.getElementById('modalClose').addEventListener('click', closeModal);
document.getElementById('cancelModal').addEventListener('click', closeModal);
document.getElementById('saveModal').addEventListener('click', saveModal);
document.getElementById('confirmCancel').addEventListener('click', closeDeleteConfirm);
document.getElementById('confirmDelete').addEventListener('click', async () => {
  if (pendingDeleteId) await nuiPost('deleteDoor', { id: pendingDeleteId });
  closeDeleteConfirm();
});

doorList.addEventListener('click', async event => {
  const button = event.target.closest('button[data-action]');
  if (!button) return;
  const id = button.dataset.id;
  const action = button.dataset.action;
  if (!doors[id]) return;

  if (action === 'toggle') {
    await nuiPost('adminToggleDoor', { id, locked: !doors[id].locked });
  } else if (action === 'edit') {
    openModal('edit', id);
  } else if (action === 'delete') {
    openDeleteConfirm(id);
  }
});

window.addEventListener('message', event => {
  const data = event.data || {};
  if (data.action === 'open') {
    doors = data.doors || {};
    app.classList.remove('hidden');
    modalBackdrop.classList.add('hidden');
    selectionBanner.classList.add('hidden');
    render();
  } else if (data.action === 'setDoors') {
    doors = data.doors || {};
    render();
  } else if (data.action === 'selecting') {
    selectionBanner.classList.toggle('hidden', !data.active);
  } else if (data.action === 'doorSelected') {
    selectedDoor = data.door;
    app.classList.remove('hidden');
    selectionBanner.classList.add('hidden');
    openModal('add');
    const coords = data.door.coords;
    document.getElementById('selectedCoords').textContent = `MODEL ${data.door.model} · ${coords.x.toFixed(2)}, ${coords.y.toFixed(2)}, ${coords.z.toFixed(2)}`;
  } else if (data.action === 'prompt') {
    gamePrompt.classList.toggle('hidden', !data.show);
    if (data.show) updatePrompt(data.locked, data.name);
  } else if (data.action === 'promptState') {
    updatePrompt(data.locked, data.name);
  } else if (data.action === 'toast') {
    toast(data.message || '', data.kind || 'info');
  }
});

function updatePrompt(locked, name) {
  const icon = document.getElementById('promptIcon');
  const state = document.getElementById('promptState');
  icon.textContent = locked ? '🔒' : '🔓';
  icon.className = `prompt-icon ${locked ? 'locked' : 'unlocked'}`;
  state.textContent = locked ? 'ΚΛΕΙΔΩΜΕΝΗ' : 'ΞΕΚΛΕΙΔΩΤΗ';
  state.className = locked ? 'red-text' : 'green-text';
  document.getElementById('promptName').textContent = name || 'Πόρτα';
}

window.addEventListener('keydown', event => {
  if (event.key !== 'Escape') return;
  if (!confirmBackdrop.classList.contains('hidden')) {
    closeDeleteConfirm();
  } else if (!modalBackdrop.classList.contains('hidden')) {
    closeModal();
  } else if (!app.classList.contains('hidden')) {
    closeAdmin();
  } else if (!selectionBanner.classList.contains('hidden')) {
    nuiPost('cancelSelection');
    selectionBanner.classList.add('hidden');
  }
});
