unit MainForm;

{$mode ObjFPC}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, ExtCtrls, StdCtrls,
  Menus, uSidebarEngine;

type

  { TfrmMain }

  TfrmMain = class(TForm)
    btnBottom: TButton;
    btnClose: TButton;
    btnFloat: TButton;
    btnLeft: TButton;
    btnNextMonitor: TButton;
    btnRight: TButton;
    btnTop: TButton;
    chkPinned: TCheckBox;
    lblStatus: TLabel;
    DragBackground: TPanel;
    procedure btnBottomClick(Sender: TObject);
    procedure btnCloseClick(Sender: TObject);
    procedure btnFloatClick(Sender: TObject);
    procedure btnLeftClick(Sender: TObject);
    procedure btnNextMonitorClick(Sender: TObject);
    procedure btnRightClick(Sender: TObject);
    procedure btnTopClick(Sender: TObject);
    procedure chkPinnedChange(Sender: TObject);
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormResize(Sender: TObject);
    procedure FormShow(Sender: TObject);
  private
    FEngine: TSidebarEngine;
    procedure EngineStatusUpdate(Sender: TObject);
  public

  end;

var
  frmMain: TfrmMain;

implementation

{$R *.lfm}

{ TfrmMain }


procedure TfrmMain.EngineStatusUpdate(Sender: TObject);
begin
  if lblStatus <> nil then
    lblStatus.Caption := FEngine.StatusText;
end;

procedure TfrmMain.btnCloseClick(Sender: TObject);
begin
  Close;
end;

procedure TfrmMain.btnFloatClick(Sender: TObject);
begin
  FEngine.SetMode(smFloating, True);
end;

procedure TfrmMain.btnLeftClick(Sender: TObject);
begin
  FEngine.SetMode(smLeft, True);
end;

procedure TfrmMain.btnBottomClick(Sender: TObject);
begin
  FEngine.SetMode(smBottom, True);
end;

procedure TfrmMain.btnNextMonitorClick(Sender: TObject);
begin
  if FEngine <> nil then
    FEngine.MoveToNextMonitor;
end;

procedure TfrmMain.btnRightClick(Sender: TObject);
begin
  FEngine.SetMode(smRight, True);
end;

procedure TfrmMain.btnTopClick(Sender: TObject);
begin
  FEngine.SetMode(smTop, True);
end;

procedure TfrmMain.chkPinnedChange(Sender: TObject);
begin
  if FEngine <> nil then
    FEngine.Pinned := chkPinned.Checked;
end;


procedure TfrmMain.FormCreate(Sender: TObject);
begin

  BorderStyle := bsNone;

  FEngine := TSidebarEngine.Create(Self, DragBackground);
  FEngine.OnStatusUpdate := @EngineStatusUpdate;
  FEngine.Pinned := chkPinned.Checked;
  EngineStatusUpdate(FEngine);
end;

procedure TfrmMain.FormDestroy(Sender: TObject);
begin
  FreeAndNil(FEngine);

end;


procedure TfrmMain.FormResize(Sender: TObject);
begin
  if FEngine <> nil then
    FEngine.Refresh;
end;

procedure TfrmMain.FormShow(Sender: TObject);
begin
  FEngine.Refresh;
end;

end.
