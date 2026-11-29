/* Bottom sheet plus the form atoms used inside them. */

import { h, qs } from './dom.js';

let current = null;
let sheetId = 0;

/**
 * Builders receive `(body, api)`. They run synchronously while the sheet is
 * being constructed, so they must never close over the sheet handle itself —
 * that is why the api is passed in rather than returned first.
 *
 * @param {object} opts
 * @param {string} opts.title
 * @param {Array<{id:string,label:string,build:(body:HTMLElement,api:object)=>void}>} [opts.tabs]
 * @param {(body:HTMLElement,api:object)=>void} [opts.build] used when there are no tabs
 * @param {string} [opts.activeTab]
 */
export function openSheet({ title, tabs = null, build = null, activeTab = null, onClose = null }) {
  closeSheet();

  const root = qs('#sheet-root');
  const app = qs('#app');
  const opener = document.activeElement;
  const background = [qs('#splash'), app].filter((el) => !el.inert);
  const body = h('div.sheet__body');
  const scrim = h('div.scrim');
  const closeBtn = h('button.sheet__close', { 'aria-label': 'Close' }, '✕');
  const grab = h('div.sheet__grab');

  const sheet = h('div.sheet', { role: 'dialog', 'aria-modal': 'true', 'aria-label': title },
    grab,
    h('div.sheet__head', null, h('h2.sheet__title', null, title), closeBtn),
  );

  const api = {
    sheet,
    body,
    activeTab,
    close: () => closeSheet(),
    refresh: () => {},
  };

  /* A builder that throws must not leave a scrim swallowing every tap, so the
     failure is contained and the sheet still closes normally. */
  const runBuild = (fn) => {
    try {
      fn?.(body, api);
    } catch (err) {
      console.error('[sheet] builder failed', err);
      body.textContent = '';
      body.append(h('div.row', null, h('div.row__text', null,
        h('div.row__label', null, 'Something went wrong'),
        h('div.row__sub', null, String(err && err.message ? err.message : err)),
      )));
    }
  };

  const rebuild = (fn, scroll = 0) => {
    body.replaceChildren();
    runBuild(fn);
    body.scrollTop = scroll;
  };

  if (tabs?.length) {
    const buttons = new Map();
    const idPrefix = `sheet-${++sheetId}`;
    body.id = `${idPrefix}-panel`;
    body.setAttribute('role', 'tabpanel');
    body.tabIndex = 0;
    const select = (id) => {
      for (const [key, btn] of buttons) {
        const selected = key === id;
        btn.classList.toggle('is-on', selected);
        btn.setAttribute('aria-selected', String(selected));
        btn.tabIndex = selected ? 0 : -1;
      }
      body.setAttribute('aria-labelledby', buttons.get(id).id);
      api.activeTab = id;
      rebuild(tabs.find((t) => t.id === id)?.build);
    };
    const tabBar = h('div.tabs', { role: 'tablist' });
    for (const tab of tabs) {
      const btn = h('button.tab', {
        id: `${idPrefix}-${tab.id}`,
        role: 'tab',
        'aria-controls': body.id,
        onclick: () => select(tab.id),
      }, tab.label);
      buttons.set(tab.id, btn);
      tabBar.append(btn);
    }
    tabBar.addEventListener('keydown', (event) => {
      const index = tabs.findIndex((tab) => buttons.get(tab.id) === event.target);
      if (index < 0) return;
      let next;
      switch (event.key) {
        case 'ArrowLeft': next = (index + tabs.length - 1) % tabs.length; break;
        case 'ArrowRight': next = (index + 1) % tabs.length; break;
        case 'Home': next = 0; break;
        case 'End': next = tabs.length - 1; break;
        default: return;
      }
      event.preventDefault();
      const { id } = tabs[next];
      select(id);
      buttons.get(id).focus();
    });
    sheet.append(tabBar, body);
    root.append(scrim, sheet);

    api.refresh = () => {
      const restoreFocus = body.contains(document.activeElement);
      rebuild(tabs.find((t) => t.id === api.activeTab)?.build, body.scrollTop);
      if (restoreFocus) body.focus({ preventScroll: true });
    };

    select(activeTab && tabs.some((t) => t.id === activeTab) ? activeTab : tabs[0].id);
  } else {
    sheet.append(body);
    root.append(scrim, sheet);
    api.refresh = () => {
      const restoreFocus = body.contains(document.activeElement);
      rebuild(build);
      if (restoreFocus) closeBtn.focus({ preventScroll: true });
    };
    runBuild(build);
  }

  requestAnimationFrame(() => {
    scrim.classList.add('is-open');
    sheet.classList.add('is-open');
  });

  const doClose = () => {
    if (current !== api) return;
    scrim.classList.remove('is-open');
    sheet.classList.remove('is-open');
    sheet.inert = true;
    for (const el of background) el.inert = false;
    current = null;
    const target = opener?.isConnected && opener !== document.body && !opener.closest('.splash.is-going, [inert], [hidden]')
      ? opener : app;
    target.focus({ preventScroll: true });
    onClose?.();
    setTimeout(() => {
      scrim.remove();
      sheet.remove();
    }, 340);
  };

  api._doClose = doClose;
  scrim.addEventListener('pointerdown', doClose);
  closeBtn.addEventListener('click', doClose);
  sheet.addEventListener('keydown', (event) => {
    if (event.key !== 'Tab') return;
    const stops = [...sheet.querySelectorAll('button, a[href], input, select, textarea, [tabindex]')]
      .filter((el) => el.tabIndex >= 0 && !el.matches(':disabled') && el.getClientRects().length);
    const edge = event.shiftKey ? stops[0] : stops.at(-1);
    if (document.activeElement !== edge) return;
    event.preventDefault();
    (event.shiftKey ? stops.at(-1) : stops[0]).focus();
  });

  /* Drag the grab handle down to dismiss. */
  let startY = null;
  const onDown = (e) => { startY = e.clientY; sheet.style.transition = 'none'; };
  const onMove = (e) => {
    if (startY == null) return;
    const dy = Math.max(0, e.clientY - startY);
    sheet.style.transform = `translateY(${dy}px)`;
  };
  const onUp = (e) => {
    if (startY == null) return;
    const dy = Math.max(0, e.clientY - startY);
    sheet.style.transition = '';
    sheet.style.transform = '';
    startY = null;
    if (dy > 90) doClose();
  };
  for (const target of [grab, sheet.querySelector('.sheet__head')]) {
    target.addEventListener('pointerdown', onDown);
    target.addEventListener('pointermove', onMove);
    target.addEventListener('pointerup', onUp);
    target.addEventListener('pointercancel', onUp);
  }

  current = api;
  for (const el of background) el.inert = true;
  closeBtn.focus({ preventScroll: true });
  return api;
}

export function closeSheet() {
  current?._doClose?.();
}

document.addEventListener('keydown', (e) => {
  if (e.key === 'Escape') closeSheet();
});

/* ==========================================================================
   Form atoms
   ========================================================================== */

export function group(title, ...children) {
  return h('div.group', null,
    title ? h('div.group__title', null, title) : null,
    ...children,
  );
}

export function note(text) {
  return h('p.group__note', null, text);
}

export function row(label, sub, control, opts = {}) {
  return h(`div.row${opts.stack ? '.row--stack' : ''}${opts.tap ? '.row--tap' : ''}`,
    opts.onclick ? { onclick: opts.onclick } : null,
    h('div.row__text', null,
      h('div.row__label', null, label),
      sub ? h('div.row__sub', null, sub) : null,
    ),
    control || null,
  );
}

export function switchRow(label, sub, value, onChange) {
  const btn = h('button.switch', {
    'aria-pressed': String(!!value),
    'aria-label': label,
    onclick: () => {
      const next = btn.getAttribute('aria-pressed') !== 'true';
      btn.setAttribute('aria-pressed', String(next));
      onChange(next);
    },
  });
  return row(label, sub, btn);
}

export function segRow(label, sub, options, value, onChange) {
  const buttons = new Map();
  const seg = h('div.seg', { role: 'group', 'aria-label': label });
  for (const opt of options) {
    const btn = h('button', {
      class: opt.value === value ? 'is-on' : '',
      onclick: () => {
        for (const [v, b] of buttons) b.classList.toggle('is-on', v === opt.value);
        onChange(opt.value);
      },
    }, opt.label);
    buttons.set(opt.value, btn);
    seg.append(btn);
  }
  return row(label, sub, seg, { stack: true });
}

export function sliderRow(label, sub, {
  min = 0, max = 1, step = 0.01, value = 0.5, format = (v) => v.toFixed(2), onInput,
}) {
  const val = h('span.val', null, format(value));
  const input = h('input.slider', {
    type: 'range',
    min: String(min),
    max: String(max),
    step: String(step),
    value: String(value),
    'aria-label': label,
    oninput: () => {
      const v = Number(input.value);
      val.textContent = format(v);
      input.style.setProperty('--fill', `${((v - min) / (max - min)) * 100}%`);
      onInput(v);
    },
  });
  input.style.setProperty('--fill', `${((value - min) / (max - min)) * 100}%`);

  return h('div.row.row--stack', null,
    h('div', { style: { display: 'flex', alignItems: 'center', gap: '12px' } },
      h('div.row__text', null,
        h('div.row__label', null, label),
        sub ? h('div.row__sub', null, sub) : null,
      ),
      val,
    ),
    input,
  );
}

export function buttonRow(label, sub, buttonLabel, onClick, kind = '') {
  return row(label, sub, h(`button.btn.btn--ghost${kind ? `.${kind}` : ''}`, {
    onclick: onClick,
    style: { padding: '9px 16px', fontSize: '13px', flex: '0 0 auto' },
  }, buttonLabel));
}

export function stepList(...items) {
  return h('div.steps', null, ...items.map((item) => h('div.step', { html: item })));
}
