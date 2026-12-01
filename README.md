## `README.md` (English)

```markdown
# uSidebarEngine — Edge-Docking & Auto-Hide Magnetic Sidebar

A single-class engine for **Lazarus / Free Pascal (LCL)** that turns any
borderless `TCustomForm` into a magnetic, edge-docking, auto-hiding sidebar.
All docking, 8‑direction resizing, magnetic edge-snap, eased auto-hide slide
and multi-monitor self-healing logic lives in `TSidebarEngine`.

## Features

- **Edge docking** to the left, right, top or bottom of the monitor.
- **8-direction resize** handled via native `WM_SYSCOMMAND` hit-testing.
- **Magnetic snap** — drag near a monitor edge to dock (24 px band).
- **Auto-hide** — when docked and not pinned, the window slides off-screen
  leaving a 4 px strip; it slides back when the mouse approaches.
- **Eased animation** (cubic in/out, 600 ms) for every slide.
- **Multi-monitor aware** — self-heals when monitors are removed or the
  window is moved off-screen; can hop to the next monitor.
- **Rich event set** for full host integration.

## Requirements

- Lazarus 2.x / FPC 3.x with LCL
- Windows (uses `Windows` unit for `GetCursorPos`, `ReleaseCapture`, `WM_SYSCOMMAND`).

## Quick start

```pascal
uses uSidebarEngine;

type
  TFormMain = class(TForm)
    DragPanel: TPanel;
    procedure FormCreate(Sender: TObject);
  private
    FEngine: TSidebarEngine;
  end;

procedure TFormMain.FormCreate(Sender: TObject);
begin
  BorderStyle := bsNone;
  FEngine := TSidebarEngine.Create(Self, DragPanel);
  FEngine.Pinned := True;
  FEngine.OnModeChange       := @EngineModeChange;
  FEngine.OnBeforeAnimation  := @EngineBeforeAnim;
  FEngine.OnAfterAnimation   := @EngineAfterAnim;
  FEngine.OnAutoHideChanged  := @EngineAutoHide;
  FEngine.OnDockChanged      := @EngineDock;
  FEngine.OnPinnedChanged    := @EnginePinned;
  FEngine.OnMonitorChanged   := @EngineMonitor;
  FEngine.OnStatusUpdate     := @EngineStatus;
  FEngine.SetMode(smRight, False);
end;
```

## Public API

| Member | Description |
|---|---|
| `Create(AForm, ADragSurface)` | Attach the engine. `ADragSurface` is the control that receives drag/resize clicks (typically a panel acting as the title bar). |
| `SetMode(AMode, AAnimate)` | Dock to `smLeft/smRight/smTop/smBottom` or `smFloating`. |
| `MoveToMonitor(AIndex)` | Move window (and dock target) to monitor index. |
| `MoveToNextMonitor` | Cycle to the next monitor. |
| `SetFormSize(W, H)` | Resize with minimum enforcement; re-docks if needed. |
| `Refresh` | Force a status update (raises `OnStatusUpdate`). |
| `Pinned` | When `True`, auto-hide is disabled and the window stays docked. |
| `Mode` | Current `TSidebarMode`. |
| `MonitorIndex` | Current monitor index (0‑based). |
| `AutoHidden` | Current auto-hide visual state. |
| `Animating` | `True` while an animation is running. |
| `ModeCaption`, `AutoHideStateCaption`, `StatusText` | Ready-made UI strings. |

## Events

| Event | Signature | When |
|---|---|---|
| `OnModeChange` | `(Sender; AMode: TSidebarMode)` | Dock mode changed (manual or magnetic). |
| `OnDockChanged` | `(Sender; AOldMode, ANewMode: TSidebarMode)` | Dock mode changed **because of edge-snap** during a drag. |
| `OnBeforeAnimation` | `(Sender; AKind: TSidebarAnimKind; const AFrom, ATo: TPointF)` | Just before an animation starts. |
| `OnAfterAnimation` | `(Sender; AKind: TSidebarAnimKind; const AFrom, ATo: TPointF)` | When an animation finishes. |
| `OnAutoHideChanged` | `(Sender; AHidden: boolean)` | Auto-hide toggled hidden/restored. |
| `OnPinnedChanged` | `(Sender; APinned: boolean)` | `Pinned` property changed. |
| `OnMonitorChanged` | `(Sender; AOldIndex, ANewIndex: integer)` | Window moved to another monitor. |
| `OnStatusUpdate` | `(Sender)` | Periodic refresh (poll timer / anim tick). |

`TSidebarAnimKind` values: `akNone`, `akDock`, `akAutoHide`, `akRestore`, `akManual`.

## Typical host code

```pascal
procedure TFormMain.EngineBeforeAnim(Sender: TObject; AKind: TSidebarAnimKind;
  const AFrom, ATo: TPointF);
begin
  // e.g. fade out a content panel before the slide
  if AKind = akAutoHide then
    ContentPanel.Enabled := False;
end;

procedure TFormMain.EngineAfterAnim(Sender: TObject; AKind: TSidebarAnimKind;
  const AFrom, ATo: TPointF);
begin
  if AKind = akAutoHide then
    ContentPanel.Enabled := True;
end;

procedure TFormMain.EngineAutoHide(Sender: TObject; AHidden: boolean);
begin
  Caption := IfThen(AHidden, 'Sidebar (hidden)', 'Sidebar');
end;
```

## Notes

- The engine owns the form's `Left/Top/Width/Height`; do not modify them
  directly while docked — use `SetMode`, `MoveToMonitor`, `SetFormSize`.
- Minimum size is 260 × 170 px (`MIN_W`, `MIN_H`).
- Animation duration is `ANIM_MS = 600` ms; edge bands and snap distances are
  constants at the top of the implementation section.
- Tested on Windows. The `Windows` unit is required for cursor polling and
  native hit-test syscommands.
```

---

## `README.it.md` (Italiano)

```markdown
# uSidebarEngine — Sidebar magnetica con dock ai bordi e auto-hide

Motore in **una sola classe** per **Lazarus / Free Pascal (LCL)** che trasforma
qualsiasi `TCustomForm` senza bordi in una sidebar magnetica, agganciabile ai
bordi del monitor e con scomparsa automatica. Tutta la logica di dock, resize a
8 direzioni, snap magnetico ai bordi, animazione ease dell'auto-hide e
auto-ripristino multi-monitor vive in `TSidebarEngine`.

## Funzionalità

- **Dock ai bordi** sinistro, destro, superiore o inferiore del monitor.
- **Resize a 8 direzioni** tramite hit-testing nativo `WM_SYSCOMMAND`.
- **Snap magnetico** — trascinando vicino al bordo del monitor la finestra si
  aggancia (banda 24 px).
- **Auto-hide** — quando è agganciata e non fissata, la finestra scivola fuori
  dallo schermo lasciando una striscia di 4 px; riappare quando il mouse si
  avvicina.
- **Animazione ease** (cubic in/out, 600 ms) per ogni scorrimento.
- **Multi-monitor** — si autocorregge quando i monitor vengono rimossi o la
  finestra finisce fuori dallo schermo; può spostarsi al monitor successivo.
- **Set completo di eventi** per l'integrazione con la form host.

## Requisiti

- Lazarus 2.x / FPC 3.x con LCL
- Windows (usa l'unit `Windows` per `GetCursorPos`, `ReleaseCapture`,
  `WM_SYSCOMMAND`).

## Avvio rapido

```pascal
uses uSidebarEngine;

type
  TFormMain = class(TForm)
    DragPanel: TPanel;
    procedure FormCreate(Sender: TObject);
  private
    FEngine: TSidebarEngine;
  end;

procedure TFormMain.FormCreate(Sender: TObject);
begin
  BorderStyle := bsNone;
  FEngine := TSidebarEngine.Create(Self, DragPanel);
  FEngine.Pinned := True;
  FEngine.OnModeChange       := @EngineModeChange;
  FEngine.OnBeforeAnimation  := @EngineBeforeAnim;
  FEngine.OnAfterAnimation   := @EngineAfterAnim;
  FEngine.OnAutoHideChanged  := @EngineAutoHide;
  FEngine.OnDockChanged      := @EngineDock;
  FEngine.OnPinnedChanged    := @EnginePinned;
  FEngine.OnMonitorChanged   := @EngineMonitor;
  FEngine.OnStatusUpdate     := @EngineStatus;
  FEngine.SetMode(smRight, False);
end;
```

## API pubblica

| Membro | Descrizione |
|---|---|
| `Create(AForm, ADragSurface)` | Aggancia il motore. `ADragSurface` è il controllo che riceve i click di drag/resize (tipicamente un pannello usato come barra del titolo). |
| `SetMode(AMode, AAnimate)` | Aggancia a `smLeft/smRight/smTop/smBottom` o `smFloating`. |
| `MoveToMonitor(AIndex)` | Sposta finestra (e target di dock) al monitor indicato. |
| `MoveToNextMonitor` | Passa al monitor successivo. |
| `SetFormSize(W, H)` | Ridimensiona rispettando i minimi; riaggancia se necessario. |
| `Refresh` | Forza un aggiornamento di stato (solleva `OnStatusUpdate`). |
| `Pinned` | Se `True`, disabilita l'auto-hide e mantiene la finestra agganciata. |
| `Mode` | `TSidebarMode` corrente. |
| `MonitorIndex` | Indice del monitor corrente (0-based). |
| `AutoHidden` | Stato visivo corrente dell'auto-hide. |
| `Animating` | `True` mentre un'animazione è in corso. |
| `ModeCaption`, `AutoHideStateCaption`, `StatusText` | Stringhe pronte per la UI. |

## Eventi

| Evento | Firma | Quando |
|---|---|---|
| `OnModeChange` | `(Sender; AMode: TSidebarMode)` | Modalità di dock cambiata (manuale o magnetica). |
| `OnDockChanged` | `(Sender; AOldMode, ANewMode: TSidebarMode)` | Modalità di dock cambiata **per snap al bordo** durante un drag. |
| `OnBeforeAnimation` | `(Sender; AKind: TSidebarAnimKind; const AFrom, ATo: TPointF)` | Subito prima dell'inizio di un'animazione. |
| `OnAfterAnimation` | `(Sender; AKind: TSidebarAnimKind; const AFrom, ATo: TPointF)` | Al termine di un'animazione. |
| `OnAutoHideChanged` | `(Sender; AHidden: boolean)` | Auto-hide passato da nascosto a ripristinato o viceversa. |
| `OnPinnedChanged` | `(Sender; APinned: boolean)` | Proprietà `Pinned` modificata. |
| `OnMonitorChanged` | `(Sender; AOldIndex, ANewIndex: integer)` | Finestra spostata su un altro monitor. |
| `OnStatusUpdate` | `(Sender)` | Aggiornamento periodico (poll timer / anim tick). |

Valori di `TSidebarAnimKind`: `akNone`, `akDock`, `akAutoHide`, `akRestore`, `akManual`.

## Codice tipico lato host

```pascal
procedure TFormMain.EngineBeforeAnim(Sender: TObject; AKind: TSidebarAnimKind;
  const AFrom, ATo: TPointF);
begin
  // es. nascondi il pannello contenuto prima dello slide
  if AKind = akAutoHide then
    ContentPanel.Enabled := False;
end;

procedure TFormMain.EngineAfterAnim(Sender: TObject; AKind: TSidebarAnimKind;
  const AFrom, ATo: TPointF);
begin
  if AKind = akAutoHide then
    ContentPanel.Enabled := True;
end;

procedure TFormMain.EngineAutoHide(Sender: TObject; AHidden: boolean);
begin
  Caption := IfThen(AHidden, 'Sidebar (nascosta)', 'Sidebar');
end;
```

## Note

- Il motore gestisce direttamente `Left/Top/Width/Height` della form; non
  modificarli direttamente mentre è agganciata — usa `SetMode`,
  `MoveToMonitor`, `SetFormSize`.
- Dimensione minima 260 × 170 px (`MIN_W`, `MIN_H`).
- Durata animazione `ANIM_MS = 600` ms; bande dei bordi e distanze di snap sono
  costanti in cima alla sezione implementation.
- Testato su Windows. L'unit `Windows` è necessaria per il polling del cursore
  e per i comandi nativi di hit-test.
```

---

### Summary of the new events

| New event | Fires when |
|---|---|
| `OnBeforeAnimation` | Right before a slide starts — includes kind + from/to points |
| `OnAfterAnimation` | Right after the slide finishes — same payload |
| `OnAutoHideChanged` | Auto-hide toggles between hidden and restored |
| `OnDockChanged` | Dock mode changes **specifically due to magnetic edge snap** (during a drag), before `OnModeChange` |
| `OnPinnedChanged` | `Pinned` property flips |
| `OnMonitorChanged` | Window is moved to a different monitor index |

You also get `Animating` and `AutoHidden` as read-only public properties, plus the `TSidebarAnimKind` enum so a host can distinguish `akDock` / `akAutoHide` / `akRestore` / `akManual` animations.