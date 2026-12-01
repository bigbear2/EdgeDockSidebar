unit uSidebarEngine;

{ ============================================================================
  Edge-Docking & Auto-Hide Magnetic Sidebar - Engine class (Lazarus/LCL)
  ----------------------------------------------------------------------------
  All docking, 8-direction resize, magnetic edge-snap, eased auto-hide slide
  and multi-monitor self-healing logic lives in this single class.

  Attach it to any borderless TForm:

      FEngine := TSidebarEngine.Create(MyForm, DragPanel);
      FEngine.Pinned := True;

  The engine takes over the form's mouse handling on the "drag background"
  control you pass in, and drives the form's Left/Top/Width/Height itself.

  Events exposed:
    OnModeChange        - dock mode changed (float/left/right/top/bottom)
    OnStatusUpdate      - periodic status refresh (poll timer / anim tick)
    OnBeforeAnimation   - fired just before an animation starts
    OnAfterAnimation    - fired when an animation finishes
    OnAutoHideChanged   - auto-hide state toggled (armed/hidden)
    OnDockChanged       - dock mode change caused by edge-snap (not manual)
    OnPinnedChanged     - Pinned property changed
    OnMonitorChanged    - window moved to another monitor
  ============================================================================ }

{$mode objfpc}{$H+}

interface

uses
  Windows, Messages,
  Classes, SysUtils, Math, Types, Controls, Forms, ExtCtrls, Graphics,
  LCLIntf, LCLType;

type
  TSidebarMode = (smFloating, smLeft, smRight, smTop, smBottom);
  TSidebarAnimKind = (akNone, akDock, akAutoHide, akRestore, akManual);

  { Callback types the engine exposes so the host form can react. }
  TModeChangeEvent = procedure(Sender: TObject; AMode: TSidebarMode) of object;
  TStatusUpdateEvent = procedure(Sender: TObject) of object;
  TSidebarProc = procedure of object;

  TBeforeAnimationEvent = procedure(Sender: TObject; AKind: TSidebarAnimKind; const AFrom, ATo: TPointF) of object;
  TAfterAnimationEvent = procedure(Sender: TObject; AKind: TSidebarAnimKind; const AFrom, ATo: TPointF) of object;
  TAutoHideChangedEvent = procedure(Sender: TObject; AHidden: boolean) of object;
  TDockChangedEvent = procedure(Sender: TObject; AOldMode, ANewMode: TSidebarMode) of object;
  TPinnedChangedEvent = procedure(Sender: TObject; APinned: boolean) of object;
  TMonitorChangedEvent = procedure(Sender: TObject; AOldIndex, ANewIndex: integer) of object;

  TSidebarEngine = class(TComponent)
  private
    FForm: TCustomForm;
    FDragSurface: TWinControl;

    FMode: TSidebarMode;
    FPinned: boolean;
    FMonitorIndex: integer;

    FSaveLeft, FSaveTop, FSaveWidth, FSaveHeight: single;
    FAutoHidden: boolean;

    FPollTimer: TTimer;
    FAnimTimer: TTimer;
    FAnimFrom: TPointF;
    FAnimTo: TPointF;
    FAnimStart: cardinal;
    FAnimActive: boolean;
    FAnimKind: TSidebarAnimKind;
    FAnimDone: TSidebarProc;
    FAnimCallback: TSidebarProc;

    FOnModeChange: TModeChangeEvent;
    FOnStatusUpdate: TStatusUpdateEvent;
    FOnBeforeAnimation: TBeforeAnimationEvent;
    FOnAfterAnimation: TAfterAnimationEvent;
    FOnAutoHideChanged: TAutoHideChangedEvent;
    FOnDockChanged: TDockChangedEvent;
    FOnPinnedChanged: TPinnedChangedEvent;
    FOnMonitorChanged: TMonitorChangedEvent;

    procedure SetPinned(AValue: boolean);

    function SideBarHwnd: HWND;
    function EdgeAt(AX, AY: single): integer;
    procedure EvaluateDockAfterMove;

    function MonitorRect(AIndex: integer): TRectF;
    function PrimaryMonitorIndex: integer;
    function MonitorUnderWindow: integer;
    procedure ValidateMonitorSetup;
    procedure MoveToMonitorInternal(AIndex: integer);

    function DockTargetPos: TPointF;
    function AutoHidePos: TPointF;
    procedure AnimateTo(const ATarget: TPointF; ADone: TSidebarProc; AKind: TSidebarAnimKind);
    procedure AnimTick(Sender: TObject);
    procedure UpdateAutoHide;
    procedure PollTick(Sender: TObject);

    procedure DoDragSurfaceMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: integer);
    procedure DoDragSurfaceMouseMove(Sender: TObject; Shift: TShiftState; X, Y: integer);
  public
    constructor Create(AForm: TCustomForm; ADragSurface: TWinControl); reintroduce;
    destructor Destroy; override;

    { Public API - call these from the host form's buttons/events. }
    procedure SetMode(AMode: TSidebarMode; AAnimate: boolean);
    procedure MoveToMonitor(AIndex: integer);
    procedure MoveToNextMonitor;
    procedure SetFormSize(AWidth, AHeight: integer);
    procedure Refresh;

    function ModeCaption: string;
    function AutoHideStateCaption: string;
    function StatusText: string;

    property Mode: TSidebarMode read FMode;
    property Pinned: boolean read FPinned write SetPinned;
    property MonitorIndex: integer read FMonitorIndex;
    property AutoHidden: boolean read FAutoHidden;
    property Animating: boolean read FAnimActive;

    property OnModeChange: TModeChangeEvent read FOnModeChange write FOnModeChange;
    property OnStatusUpdate: TStatusUpdateEvent read FOnStatusUpdate write FOnStatusUpdate;
    property OnBeforeAnimation: TBeforeAnimationEvent read FOnBeforeAnimation write FOnBeforeAnimation;
    property OnAfterAnimation: TAfterAnimationEvent read FOnAfterAnimation write FOnAfterAnimation;
    property OnAutoHideChanged: TAutoHideChangedEvent read FOnAutoHideChanged write FOnAutoHideChanged;
    property OnDockChanged: TDockChangedEvent read FOnDockChanged write FOnDockChanged;
    property OnPinnedChanged: TPinnedChangedEvent read FOnPinnedChanged write FOnPinnedChanged;
    property OnMonitorChanged: TMonitorChangedEvent read FOnMonitorChanged write FOnMonitorChanged;
  end;

implementation

type
  TWinControlAccess = class(TWinControl);

const
  EDGE_BAND = 6;
  DOCK_SNAP = 24;
  AUTOHIDE_STRIP = 4;
  MIN_W = 260;
  MIN_H = 170;
  ANIM_MS = 600;

  SC_EDGE_LEFT = $F001;
  SC_EDGE_RIGHT = $F002;
  SC_EDGE_TOP = $F003;
  SC_EDGE_TOPLEFT = $F004;
  SC_EDGE_TOPRIGHT = $F005;
  SC_EDGE_BOTTOM = $F006;
  SC_EDGE_BOTTOMLEFT = $F007;
  SC_EDGE_BOTTOMRIGHT = $F008;
  SC_DRAG_MOVE = $F012;

  EK_NONE = 0;
  EK_LEFT = 1;
  EK_RIGHT = 2;
  EK_TOP = 3;
  EK_BOTTOM = 4;
  EK_TOPLEFT = 5;
  EK_TOPRIGHT = 6;
  EK_BOTTOMLEFT = 7;
  EK_BOTTOMRIGHT = 8;

function EaseInOutCubic(AT: single): single;
begin
  if AT < 0.5 then
    Result := 4 * AT * AT * AT
  else
    Result := 1 - Power(-2 * AT + 2, 3) / 2;
end;

{ ---------------------------------------------------------------------------- }
{ Construction / destruction                                                    }
{ ---------------------------------------------------------------------------- }

constructor TSidebarEngine.Create(AForm: TCustomForm; ADragSurface: TWinControl);
begin
  inherited Create(AForm);
  FForm := AForm;
  FDragSurface := ADragSurface;

  FMode := smFloating;
  FPinned := False;
  FAutoHidden := False;

  FSaveLeft := FForm.Left;
  FSaveTop := FForm.Top;
  FSaveWidth := FForm.Width;
  FSaveHeight := FForm.Height;

  FMonitorIndex := MonitorUnderWindow;
  if FMonitorIndex < 0 then
    FMonitorIndex := PrimaryMonitorIndex;

  { Hook the drag surface so the engine owns move/resize. }
  if FDragSurface <> nil then
  begin
    TWinControlAccess(FDragSurface).OnMouseDown := @DoDragSurfaceMouseDown;
    TWinControlAccess(FDragSurface).OnMouseMove := @DoDragSurfaceMouseMove;
  end;

  FPollTimer := TTimer.Create(Self);
  FPollTimer.Interval := 400;
  FPollTimer.OnTimer := @PollTick;
  FPollTimer.Enabled := True;

  FAnimTimer := TTimer.Create(Self);
  FAnimTimer.Interval := 16;
  FAnimTimer.OnTimer := @AnimTick;
  FAnimTimer.Enabled := False;
end;

destructor TSidebarEngine.Destroy;
begin
  if FPollTimer <> nil then FPollTimer.Enabled := False;
  if FAnimTimer <> nil then FAnimTimer.Enabled := False;
  inherited;
end;

procedure TSidebarEngine.SetPinned(AValue: boolean);
begin
  if FPinned = AValue then Exit;
  FPinned := AValue;
  if Assigned(FOnPinnedChanged) then
    FOnPinnedChanged(Self, FPinned);
  if FMode <> smFloating then
  begin
    if FPinned then
    begin
      FAutoHidden := False;
      AnimateTo(DockTargetPos, nil, akDock);
    end;
    UpdateAutoHide;
  end;
end;

{ ---------------------------------------------------------------------------- }
{ Native hit-testing & WM_SYSCOMMAND loops                                      }
{ ---------------------------------------------------------------------------- }

function TSidebarEngine.SideBarHwnd: HWND;
begin
  Result := FForm.Handle;
end;

function TSidebarEngine.EdgeAt(AX, AY: single): integer;
var
  L, R, T, B: boolean;
begin
  L := AX < EDGE_BAND;
  R := AX > FForm.Width - EDGE_BAND;
  T := AY < EDGE_BAND;
  B := AY > FForm.Height - EDGE_BAND;
  if T and L then Exit(EK_TOPLEFT);
  if T and R then Exit(EK_TOPRIGHT);
  if B and L then Exit(EK_BOTTOMLEFT);
  if B and R then Exit(EK_BOTTOMRIGHT);
  if L then Exit(EK_LEFT);
  if R then Exit(EK_RIGHT);
  if T then Exit(EK_TOP);
  if B then Exit(EK_BOTTOM);
  Result := EK_NONE;
end;

procedure TSidebarEngine.DoDragSurfaceMouseMove(Sender: TObject; Shift: TShiftState; X, Y: integer);
var
  Cur: TCursor;
begin
  if Shift = [] then;
  case EdgeAt(X, Y) of
    EK_LEFT, EK_RIGHT: Cur := crSizeWE;
    EK_TOP, EK_BOTTOM: Cur := crSizeNS;
    EK_TOPLEFT, EK_BOTTOMRIGHT: Cur := crSizeNWSE;
    EK_TOPRIGHT, EK_BOTTOMLEFT: Cur := crSizeNESW;
    else
      Cur := crDefault;
  end;
  if FDragSurface <> nil then
    FDragSurface.Cursor := Cur;
end;

procedure TSidebarEngine.DoDragSurfaceMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: integer);
var
  Edge, SysCmd: integer;
begin
  if Shift = [] then;
  if Button <> mbLeft then Exit;

  Edge := EdgeAt(X, Y);
  case Edge of
    EK_LEFT: SysCmd := SC_EDGE_LEFT;
    EK_RIGHT: SysCmd := SC_EDGE_RIGHT;
    EK_TOP: SysCmd := SC_EDGE_TOP;
    EK_BOTTOM: SysCmd := SC_EDGE_BOTTOM;
    EK_TOPLEFT: SysCmd := SC_EDGE_TOPLEFT;
    EK_TOPRIGHT: SysCmd := SC_EDGE_TOPRIGHT;
    EK_BOTTOMLEFT: SysCmd := SC_EDGE_BOTTOMLEFT;
    EK_BOTTOMRIGHT: SysCmd := SC_EDGE_BOTTOMRIGHT;
    else
      SysCmd := SC_DRAG_MOVE;
  end;

  ReleaseCapture;
  SendMessage(SideBarHwnd, WM_SYSCOMMAND, SysCmd, 0);

  if FForm.Width < MIN_W then FForm.Width := MIN_W;
  if FForm.Height < MIN_H then FForm.Height := MIN_H;
  FSaveWidth := FForm.Width;
  FSaveHeight := FForm.Height;
  EvaluateDockAfterMove;
end;

procedure TSidebarEngine.EvaluateDockAfterMove;
var
  Mon: TRectF;
  NewMode: TSidebarMode;
  MonIdx: integer;
begin
  MonIdx := MonitorUnderWindow;
  if MonIdx < 0 then MonIdx := FMonitorIndex;
  FMonitorIndex := MonIdx;
  Mon := MonitorRect(MonIdx);

  NewMode := smFloating;
  if FForm.Left <= Mon.Left + DOCK_SNAP then
    NewMode := smLeft
  else if FForm.Left + FForm.Width >= Mon.Right - DOCK_SNAP then
    NewMode := smRight
  else if FForm.Top <= Mon.Top + DOCK_SNAP then
    NewMode := smTop
  else if FForm.Top + FForm.Height >= Mon.Bottom - DOCK_SNAP then
    NewMode := smBottom;

  if NewMode <> FMode then
  begin
    if Assigned(FOnDockChanged) then
      FOnDockChanged(Self, FMode, NewMode);
    SetMode(NewMode, True);
  end
  else if FMode <> smFloating then
  begin
    FSaveLeft := Min(Max(single(FForm.Left), Mon.Left), Mon.Right - single(FForm.Width));
    FSaveTop := Min(Max(single(FForm.Top), Mon.Top), Mon.Bottom - single(FForm.Height));
    FForm.Left := Round(DockTargetPos.X);
    FForm.Top := Round(DockTargetPos.Y);
  end
  else
  begin
    FSaveLeft := Min(Max(single(FForm.Left), Mon.Left), Mon.Right - single(FForm.Width));
    FSaveTop := Min(Max(single(FForm.Top), Mon.Top), Mon.Bottom - single(FForm.Height));
    FForm.Left := Round(FSaveLeft);
    FForm.Top := Round(FSaveTop);
  end;
end;

{ ---------------------------------------------------------------------------- }
{ Monitor helpers (LCL: Screen.Monitors)                                        }
{ ---------------------------------------------------------------------------- }

function TSidebarEngine.MonitorRect(AIndex: integer): TRectF;
begin
  Result := Default(TRectF);
  if (AIndex >= 0) and (AIndex < Screen.MonitorCount) then
  begin
    Result.Left := Screen.Monitors[AIndex].Left;
    Result.Top := Screen.Monitors[AIndex].Top;
    Result.Right := Screen.Monitors[AIndex].Left + Screen.Monitors[AIndex].Width;
    Result.Bottom := Screen.Monitors[AIndex].Top + Screen.Monitors[AIndex].Height;
  end;
end;

function TSidebarEngine.PrimaryMonitorIndex: integer;
var
  I: integer;
begin
  Result := 0;
  for I := 0 to Screen.MonitorCount - 1 do
    if Screen.Monitors[I].Primary then
      Exit(I);
end;

function TSidebarEngine.MonitorUnderWindow: integer;
var
  I: integer;
  R: TRectF;
  CX, CY: single;
begin
  Result := -1;
  CX := FForm.Left + FForm.Width / 2;
  CY := FForm.Top + FForm.Height / 2;
  for I := 0 to Screen.MonitorCount - 1 do
  begin
    R := MonitorRect(I);
    if (CX >= R.Left) and (CX < R.Right) and (CY >= R.Top) and (CY < R.Bottom) then
      Exit(I);
  end;
end;

procedure TSidebarEngine.ValidateMonitorSetup;
var
  Mon: TRectF;
begin
  if (FMonitorIndex < 0) or (FMonitorIndex >= Screen.MonitorCount) then
  begin
    FMonitorIndex := PrimaryMonitorIndex;
    if FMode = smFloating then
    begin
      Mon := MonitorRect(FMonitorIndex);
      FSaveLeft := Mon.Left + 80;
      FSaveTop := Mon.Top + 80;
    end;
  end
  else
  begin
    Mon := MonitorRect(FMonitorIndex);
    if FMode = smFloating then
    begin
      if (FSaveLeft < Mon.Left - FForm.Width) or (FSaveLeft > Mon.Right - 40) or (FSaveTop < Mon.Top - FForm.Height) or
        (FSaveTop > Mon.Bottom - 40) then
      begin
        FSaveLeft := Mon.Left + 80;
        FSaveTop := Mon.Top + 80;
      end;
    end;
  end;
  FSaveWidth := Max(FSaveWidth, single(MIN_W));
  FSaveHeight := Max(FSaveHeight, single(MIN_H));
end;

procedure TSidebarEngine.MoveToMonitorInternal(AIndex: integer);
var
  OldIdx: integer;
begin
  if (AIndex < 0) or (AIndex >= Screen.MonitorCount) then Exit;
  OldIdx := FMonitorIndex;
  FMonitorIndex := AIndex;
  if FMode = smFloating then
  begin
    FSaveLeft := MonitorRect(AIndex).Left + 80;
    FSaveTop := MonitorRect(AIndex).Top + 80;
    FForm.Left := Round(FSaveLeft);
    FForm.Top := Round(FSaveTop);
  end
  else
  begin
    FForm.Left := Round(DockTargetPos.X);
    FForm.Top := Round(DockTargetPos.Y);
  end;
  if OldIdx <> FMonitorIndex then
  begin
    if Assigned(FOnMonitorChanged) then
      FOnMonitorChanged(Self, OldIdx, FMonitorIndex);
  end;
  Refresh;
end;

{ ---------------------------------------------------------------------------- }
{ Dock geometry, animation & auto-hide                                          }
{ ---------------------------------------------------------------------------- }

function TSidebarEngine.DockTargetPos: TPointF;
var
  Mon: TRectF;
begin
  Mon := MonitorRect(FMonitorIndex);
  case FMode of
    smLeft:
      Result := TPointF.Create(Mon.Left, Min(Max(FSaveTop, Mon.Top), Mon.Bottom - single(FForm.Height)));
    smRight:
      Result := TPointF.Create(Mon.Right - single(FForm.Width), Min(Max(FSaveTop, Mon.Top), Mon.Bottom - single(FForm.Height)));
    smTop:
      Result := TPointF.Create(Min(Max(FSaveLeft, Mon.Left), Mon.Right - single(FForm.Width)), Mon.Top);
    smBottom:
      Result := TPointF.Create(Min(Max(FSaveLeft, Mon.Left), Mon.Right - single(FForm.Width)), Mon.Bottom - single(FForm.Height));
    else
      Result := TPointF.Create(FSaveLeft, FSaveTop);
  end;
end;

function TSidebarEngine.AutoHidePos: TPointF;
var
  Mon: TRectF;
begin
  Mon := MonitorRect(FMonitorIndex);
  case FMode of
    smLeft:
      Result := TPointF.Create(Mon.Left - FForm.Width + AUTOHIDE_STRIP, FForm.Top);
    smRight:
      Result := TPointF.Create(Mon.Right - AUTOHIDE_STRIP, FForm.Top);
    smTop:
      Result := TPointF.Create(FForm.Left, Mon.Top - FForm.Height + AUTOHIDE_STRIP);
    smBottom:
      Result := TPointF.Create(FForm.Left, Mon.Bottom - AUTOHIDE_STRIP);
    else
      Result := TPointF.Create(FForm.Left, FForm.Top);
  end;
end;

procedure TSidebarEngine.SetMode(AMode: TSidebarMode; AAnimate: boolean);
var
  Target: TPointF;
  Mon: TRectF;
  WasMode: TSidebarMode;
begin
  if AMode = FMode then Exit;
  WasMode := FMode;
  FMode := AMode;
  FAutoHidden := False;

  if FMode = smFloating then
  begin
    FSaveLeft := FForm.Left;
    FSaveTop := FForm.Top;
    if AAnimate then
      AnimateTo(TPointF.Create(FForm.Left, FForm.Top), nil, akRestore);
  end
  else
  begin
    Mon := MonitorRect(FMonitorIndex);
    FSaveLeft := Min(Max(single(FForm.Left), Mon.Left), Mon.Right - single(FForm.Width));
    FSaveTop := Min(Max(single(FForm.Top), Mon.Top), Mon.Bottom - single(FForm.Height));
    Target := DockTargetPos;
    if AAnimate then
      AnimateTo(Target, nil, akDock)
    else
    begin
      FForm.Left := Round(Target.X);
      FForm.Top := Round(Target.Y);
    end;
    if not FPinned then
      UpdateAutoHide;
  end;

  if (WasMode <> FMode) and Assigned(FOnModeChange) then
    FOnModeChange(Self, FMode);
  Refresh;
end;

procedure TSidebarEngine.AnimateTo(const ATarget: TPointF; ADone: TSidebarProc; AKind: TSidebarAnimKind);
begin
  FAnimFrom := TPointF.Create(FForm.Left, FForm.Top);
  FAnimTo := ATarget;
  FAnimStart := GetTickCount;
  FAnimDone := ADone;
  FAnimKind := AKind;
  FAnimActive := True;

  if Assigned(FOnBeforeAnimation) then
    FOnBeforeAnimation(Self, FAnimKind, FAnimFrom, FAnimTo);

  FAnimTimer.Enabled := True;
end;

procedure TSidebarEngine.AnimTick(Sender: TObject);
var
  T: single;
  OldLeft, OldTop: integer;
  From, ToPt: TPointF;
  Kind: TSidebarAnimKind;
begin
  if not FAnimActive then
  begin
    FAnimTimer.Enabled := False;
    Exit;
  end;

  From := FAnimFrom;
  ToPt := FAnimTo;
  Kind := FAnimKind;

  T := Min(single(GetTickCount - FAnimStart) / single(ANIM_MS), single(1.0));
  OldLeft := FForm.Left;
  OldTop := FForm.Top;
  FForm.Left := Round(FAnimFrom.X + (FAnimTo.X - FAnimFrom.X) * EaseInOutCubic(T));
  FForm.Top := Round(FAnimFrom.Y + (FAnimTo.Y - FAnimFrom.Y) * EaseInOutCubic(T));

  if (FForm.Left <> OldLeft) or (FForm.Top <> OldTop) then
    Refresh;

  if T >= 1.0 then
  begin
    FAnimActive := False;
    FAnimTimer.Enabled := False;
    FAnimKind := akNone;

    if Assigned(FOnAfterAnimation) then
      FOnAfterAnimation(Self, Kind, From, ToPt);

    if Assigned(FAnimDone) then
    begin
      FAnimCallback := FAnimDone;
      FAnimDone := nil;
      FAnimCallback;
    end;
  end;
end;

procedure TSidebarEngine.UpdateAutoHide;
var
  Cur: TPoint;
  R: TRect;
begin
  if (FMode = smFloating) or FPinned or (not FForm.Visible) or FAnimActive then
    Exit;
  if not GetCursorPos(Cur) then Exit;
  R := Types.Rect(FForm.Left, FForm.Top, FForm.Left + FForm.Width, FForm.Top + FForm.Height);
  InflateRect(R, DOCK_SNAP, DOCK_SNAP);
  if PtInRect(R, Cur) then
  begin
    if FAutoHidden then
    begin
      FAutoHidden := False;
      if Assigned(FOnAutoHideChanged) then
        FOnAutoHideChanged(Self, False);
      AnimateTo(DockTargetPos, nil, akRestore);
    end;
  end
  else if not FAutoHidden then
  begin
    FAutoHidden := True;
    if Assigned(FOnAutoHideChanged) then
      FOnAutoHideChanged(Self, True);
    AnimateTo(AutoHidePos, nil, akAutoHide);
  end;
end;

procedure TSidebarEngine.PollTick(Sender: TObject);
begin
  if (FMode = smFloating) and (not FAnimActive) then
  begin
    if (FForm.Left < MonitorRect(FMonitorIndex).Left - FForm.Width) or (FForm.Left > MonitorRect(FMonitorIndex).Right - 40) or
      (FForm.Top < MonitorRect(FMonitorIndex).Top - FForm.Height) or (FForm.Top > MonitorRect(FMonitorIndex).Bottom - 40) then
    begin
      ValidateMonitorSetup;
      FForm.Left := Round(FSaveLeft);
      FForm.Top := Round(FSaveTop);
    end;
  end
  else if FMode <> smFloating then
  begin
    if (FMonitorIndex < 0) or (FMonitorIndex >= Screen.MonitorCount) then
    begin
      FMonitorIndex := PrimaryMonitorIndex;
      FForm.Left := Round(DockTargetPos.X);
      FForm.Top := Round(DockTargetPos.Y);
    end;
  end;
  UpdateAutoHide;
  Refresh;
end;

{ ---------------------------------------------------------------------------- }
{ Public API                                                                    }
{ ---------------------------------------------------------------------------- }

procedure TSidebarEngine.MoveToMonitor(AIndex: integer);
begin
  MoveToMonitorInternal(AIndex);
end;

procedure TSidebarEngine.MoveToNextMonitor;
begin
  if Screen.MonitorCount > 0 then
    MoveToMonitorInternal((FMonitorIndex + 1) mod Screen.MonitorCount);
end;

procedure TSidebarEngine.SetFormSize(AWidth, AHeight: integer);
begin
  if AWidth < MIN_W then AWidth := MIN_W;
  if AHeight < MIN_H then AHeight := MIN_H;
  FSaveWidth := AWidth;
  FSaveHeight := AHeight;
  FForm.Width := AWidth;
  FForm.Height := AHeight;
  if FMode <> smFloating then
  begin
    FForm.Left := Round(DockTargetPos.X);
    FForm.Top := Round(DockTargetPos.Y);
  end;
  Refresh;
end;

procedure TSidebarEngine.Refresh;
begin
  if Assigned(FOnStatusUpdate) then
    FOnStatusUpdate(Self);
end;

function TSidebarEngine.ModeCaption: string;
begin
  case FMode of
    smLeft: Result := 'Dock: Left';
    smRight: Result := 'Dock: Right';
    smTop: Result := 'Dock: Top';
    smBottom: Result := 'Dock: Bottom';
    else
      Result := 'Float';
  end;
end;

function TSidebarEngine.AutoHideStateCaption: string;
begin
  if FMode = smFloating then
    Result := 'off (floating)'
  else if FPinned then
    Result := 'off (pinned)'
  else if FAutoHidden then
    Result := 'hidden'
  else
    Result := 'armed';
end;

function TSidebarEngine.StatusText: string;
begin
  Result := Format('%s | Monitor: %d/%d | Auto-Hide: %s' + LineEnding + 'Pos: %d, %d | Size: %d x %d',
    [ModeCaption, FMonitorIndex + 1, Screen.MonitorCount, AutoHideStateCaption, FForm.Left, FForm.Top, FForm.Width, FForm.Height]);
end;

end.
