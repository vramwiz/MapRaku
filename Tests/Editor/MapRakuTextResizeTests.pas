// 通常文字・記号内の文字・変形済み文字のハンドル操作と履歴・保存を検証する。
unit MapRakuTextResizeTests;

interface

procedure CheckMapRakuTextResize;

implementation

uses
  System.SysUtils, System.Types, System.Classes, System.Math, Vcl.Controls, Vcl.Graphics,
  MapRakuDocument, MapRakuDocumentJson, MapRakuEditHistory,
  MapRakuEditorState, MapRakuSymbols, MapRakuLayerGeometry,
  MapRakuProjectiveTransform, MapRakuSelectionGeometry,
  MapRakuCanvasInteraction, MapRakuGroupInteraction,
  MapRakuTransformInteraction, MapRakuTestSupport;

type
  TResizeTarget = (rtStandalone, rtStationName, rtTransformedStationName);

  TTextResizeFixture = class
  public
    Document, Restored: TVectArtDocument;
    History: TVectArtEditHistory;
    State: TVectArtEditorState;
    Text: TMapRakuTextLayer;
    Group: TMapRakuGroupLayer;
    Interaction: TVectArtCanvasInteraction;
    GroupDrag: TMapRakuGroupDrag;
    TransformInteraction: TMapRakuTransformInteraction;
    Target: TResizeTarget;
    Zoom: Single;
    constructor Create(ATarget: TResizeTarget; AZoom: Single);
    destructor Destroy; override;
    function Geometry: TVectArtSelectionGeometry;
    procedure Drag(Handle: TVectArtSelectionHandle; Shift: TShiftState);
  end;

function TextQuad(Text: TMapRakuTextLayer): TMapRakuQuad;
begin
  Check(TryGetMapRakuLayerQuad(Text, Result), 'Text must have a selection quad');
end;

function QuadSize(const Quad: TMapRakuQuad): TPointF;
begin
  Result := PointF(Hypot(Quad[1].X - Quad[0].X, Quad[1].Y - Quad[0].Y),
    Hypot(Quad[3].X - Quad[0].X, Quad[3].Y - Quad[0].Y));
end;

procedure CheckQuad(const Expected, Actual: TMapRakuQuad; const Context: string);
var
  I: Integer;
begin
  for I := 0 to 3 do
    Check((Abs(Expected[I].X - Actual[I].X) < 0.001) and
      (Abs(Expected[I].Y - Actual[I].Y) < 0.001), Context);
end;

constructor TTextResizeFixture.Create(ATarget: TResizeTarget; AZoom: Single);
var
  Transform: TMapRakuTransform;
begin
  inherited Create;
  Target := ATarget;
  Zoom := AZoom;
  Document := TVectArtDocument.Create;
  Restored := TVectArtDocument.Create;
  History := TVectArtEditHistory.Create;
  State := TVectArtEditorState.Create;
  State.CurrentTool := vetSelect;
  if Target = rtStandalone then
  begin
    Text := TMapRakuTextLayer.Create('Text', RectF(-80, -30, 80, 30),
      '千里丘', 'Yu Gothic UI', 36, 0, clBlack);
    Document.InsertLayer(1, Text);
    Document.SetSelectedLayers([1]);
  end
  else
  begin
    Group := CreateMapSymbol(0, '千里丘');
    Document.InsertLayer(1, Group);
    Text := TMapRakuTextLayer(Group[2]);
    State.OpenGroup := Group;
    State.SetOpenGroupChildren([Text]);
    Document.SetSelectedLayers([]);
  end;
  if Target = rtTransformedStationName then
  begin
    Text.RotationDegrees := 25;
    Transform := TMapRakuTransform.Identity;
    Transform.Values[0] := 1.2;
    Transform.Values[4] := 1.2;
    Transform.Values[2] := 16;
    Text.Transform := Transform;
  end;
  Interaction := TVectArtCanvasInteraction.Create;
  Interaction.EditHistory := History;
  Interaction.Configure(Document, Rect(0, 0, Round(1920 * Zoom),
    Round(1080 * Zoom)), Zoom);
  GroupDrag := TMapRakuGroupDrag.Create;
  TransformInteraction := TMapRakuTransformInteraction.Create;
  TransformInteraction.Configure(Document, History, State,
    Rect(0, 0, Round(1920 * Zoom), Round(1080 * Zoom)), Zoom);
end;

destructor TTextResizeFixture.Destroy;
begin
  TransformInteraction.Free;
  GroupDrag.Free;
  Interaction.Free;
  History.Free;
  State.Free;
  Restored.Free;
  Document.Free;
  inherited Destroy;
end;

function TTextResizeFixture.Geometry: TVectArtSelectionGeometry;
var
  Bounds: TRectF;
begin
  case Target of
    rtStandalone:
      Check(Interaction.CurrentSelectionGeometry(Result), 'Standalone frame');
    rtStationName:
    begin
      Bounds := Text.Bounds;
      Result := BuildSelectionGeometry(Rect(
        Round((Bounds.Left + 960) * Zoom), Round((Bounds.Top + 540) * Zoom),
        Round((Bounds.Right + 960) * Zoom), Round((Bounds.Bottom + 540) * Zoom)),
        SelectionFrameOffset(0, Zoom));
    end;
    rtTransformedStationName:
      Check(TransformInteraction.Geometry(Result), 'Transformed station frame');
  end;
end;

procedure TTextResizeFixture.Drag(Handle: TVectArtSelectionHandle;
  Shift: TShiftState);
var
  G: TVectArtSelectionGeometry;
  P, Delta: TPoint;
  Q: TMapRakuQuad;
  Direction: TPointF;
  I: Integer;
begin
  Shift := Shift + [ssLeft];
  G := Geometry;
  P := G.Handles[Handle].CenterPoint;
  Q := TextQuad(Text);
  Direction := PointF(0, 0);
  if Handle in [vshTopLeft, vshLeft, vshBottomLeft] then Direction := Q[0] - Q[1];
  if Handle in [vshTopRight, vshRight, vshBottomRight] then Direction := Q[1] - Q[0];
  if Handle in [vshTopLeft, vshTop, vshTopRight] then Direction := Direction + Q[0] - Q[3];
  if Handle in [vshBottomLeft, vshBottom, vshBottomRight] then Direction := Direction + Q[3] - Q[0];
  Direction := Direction * (40 * Zoom / Hypot(Direction.X, Direction.Y));
  Delta := Point(Round(Direction.X), Round(Direction.Y));
  case Target of
    rtStandalone:
      Check(Interaction.MouseDown(mbLeft, Shift, P.X, P.Y), 'Start text resize');
    rtStationName:
      GroupDrag.BeginResize(Document, [Text], P, Handle, Text.Bounds);
    rtTransformedStationName:
      Check(TransformInteraction.MouseDown(Shift, P.X, P.Y), 'Start transformed text resize');
  end;
  // 複数の移動通知を経ても、固定する辺と最終倍率がずれないことを確認する。
  for I := 1 to 2 do
    case Target of
      rtStandalone:
        Check(Interaction.MouseMove(Shift, P.X + Delta.X * I div 2,
          P.Y + Delta.Y * I div 2), 'Move text resize');
      rtStationName:
        Check(GroupDrag.UpdateMoveOrResize(Shift, P.X + Delta.X * I div 2,
          P.Y + Delta.Y * I div 2, Zoom), 'Move station text resize');
      rtTransformedStationName:
        Check(TransformInteraction.MouseMove(Shift, P.X + Delta.X * I div 2,
          P.Y + Delta.Y * I div 2), 'Move transformed text resize');
    end;
  case Target of
    rtStandalone: Check(Interaction.MouseUp(mbLeft), 'Finish text resize');
    rtStationName: Check(GroupDrag.Finish(History), 'Finish station text resize');
    rtTransformedStationName: Check(TransformInteraction.Finish, 'Finish transformed text resize');
  end;
end;

procedure CheckResizeCase(Target: TResizeTarget;
  Handle: TVectArtSelectionHandle; Shift: TShiftState; Zoom: Single);
var
  Fixture: TTextResizeFixture;
  Before, After: TMapRakuQuad;
  BeforeSize, AfterSize: TPointF;
  BeforeFrame: TRectF;
  FontSize: Single;
  LabelText, Error: string;
  RestoredText: TMapRakuTextLayer;
  I: Integer;
begin
  LabelText := Format('target=%d handle=%d zoom=%.2f', [Ord(Target), Ord(Handle), Zoom]);
  Fixture := TTextResizeFixture.Create(Target, Zoom);
  try
    Before := TextQuad(Fixture.Text);
    BeforeSize := QuadSize(Before);
    FontSize := Fixture.Text.FontSize;
    if Fixture.Group <> nil then BeforeFrame := TVectArtRectangleLayer(Fixture.Group[0]).Bounds;
    Fixture.Drag(Handle, Shift);
    After := TextQuad(Fixture.Text);
    AfterSize := QuadSize(After);
    if (ssShift in Shift) or (Handle in [vshTopLeft, vshTopRight, vshBottomRight, vshBottomLeft]) then
      Check((AfterSize.X > BeforeSize.X + 1) and
        (Abs(AfterSize.X / BeforeSize.X - AfterSize.Y / BeforeSize.Y) < 0.001),
        'Uniform scaling: ' + LabelText)
    else if Handle in [vshLeft, vshRight] then
      Check((AfterSize.X > BeforeSize.X + 1) and (Abs(AfterSize.Y - BeforeSize.Y) < 0.001),
        'Horizontal handle changes width only: ' + LabelText)
    else
      Check((AfterSize.Y > BeforeSize.Y + 1) and (Abs(AfterSize.X - BeforeSize.X) < 0.001),
        'Vertical handle changes height only: ' + LabelText);
    if not (ssShift in Shift) then
    begin
      for I := 0 to 3 do
        if ((Handle = vshTop) and (I in [2, 3])) or
          ((Handle = vshRight) and (I in [0, 3])) or
          ((Handle = vshBottom) and (I in [0, 1])) or
          ((Handle = vshLeft) and (I in [1, 2])) then
          Check(Hypot(After[I].X - Before[I].X, After[I].Y - Before[I].Y) < 0.001,
            'Opposite edge stays fixed: ' + LabelText);
    end;
    Check(SameValue(Fixture.Text.FontSize, FontSize), 'Font size stays unchanged: ' + LabelText);
    Check(Fixture.Text.TransformMode = slttmUniformScale, 'Side drag preserves corner mode');
    if Fixture.Group <> nil then
      Check(TVectArtRectangleLayer(Fixture.Group[0]).Bounds.EqualsTo(BeforeFrame), 'Station frame stays unchanged');
    Check(Fixture.History.CanUndo, 'Resize creates undo history');
    Fixture.History.Undo;
    CheckQuad(Before, TextQuad(Fixture.Text), 'Resize undo: ' + LabelText);
    Check(not Fixture.History.CanUndo, 'Resize is one undo step');
    Fixture.History.Redo;
    CheckQuad(After, TextQuad(Fixture.Text), 'Resize redo: ' + LabelText);
    Check(TryDeserializeVectArtDocument(SerializeVectArtDocument(Fixture.Document),
      Fixture.Restored, Error), 'Resize JSON: ' + Error);
    if Target = rtStandalone then RestoredText := TMapRakuTextLayer(Fixture.Restored[1])
    else RestoredText := TMapRakuTextLayer(TMapRakuGroupLayer(Fixture.Restored[1])[2]);
    CheckQuad(After, TextQuad(RestoredText), 'Resize JSON geometry: ' + LabelText);
  finally
    Fixture.Free;
  end;
end;

procedure CheckMapRakuTextResize;
var
  Target: TResizeTarget;
  Handle: TVectArtSelectionHandle;
begin
  for Target := Low(TResizeTarget) to High(TResizeTarget) do
  begin
    for Handle := vshTopLeft to vshLeft do
      CheckResizeCase(Target, Handle, [], 1);
    for Handle in [vshTop, vshRight, vshBottom, vshLeft] do
    begin
      CheckResizeCase(Target, Handle, [ssShift], 1);
      CheckResizeCase(Target, Handle, [], 0.75);
      CheckResizeCase(Target, Handle, [], 1.5);
    end;
  end;
  Writeln('PASS: text handle resizing, station children, rotated transforms, Shift, zoom, undo/redo, JSON');
end;

end.
