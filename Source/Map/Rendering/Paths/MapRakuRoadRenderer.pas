// 道路の縁と本体を分離描画し、同層の合成と接続部の内側の縁除外に対応する。
unit MapRakuRoadRenderer;
interface
uses System.Skia, System.UITypes, Vcl.Graphics, MapRakuDocument;
procedure DrawMapRoad(const Canvas: ISkCanvas; const Path: ISkPath;
  Layer: TVectArtPathLayer; Opacity: Single; Pass: Integer;
  const EdgeClip: ISkPath = nil);
// 本体と同じ線端・曲線・変換を使い、接続相手の塗り領域を返す。
function BuildMapRoadFillPath(Layer: TVectArtPathLayer): ISkPath;
implementation
uses System.Math, MapRakuVariableWidthRenderer, MapRakuShapePath;
function RoadStrokePaint(Layer: TVectArtPathLayer): ISkPaint;
begin
  Result := TSkPaint.Create(TSkPaintStyle.Stroke);
  Result.AntiAlias := True;
  Result.StrokeJoin := TSkStrokeJoin.Round;
  if Layer.LineCap = vlcRound then Result.StrokeCap := TSkStrokeCap.Round
  else Result.StrokeCap := TSkStrokeCap.Square;
end;
function BuildMapRoadFillPath(Layer: TVectArtPathLayer): ISkPath;
var Center: ISkPath; Paint: ISkPaint;
begin
  Center := BuildMapRakuPath(Layer);
  if Center = nil then Exit(nil);
  if Layer.LineCap = vlcTriangle then
    Result := BuildMapRakuVariableWidthPath(Center, UniformMapRakuStrokeWidthPoints,
      Layer.StrokeWidth, Layer.LineCap, Layer.Vertices)
  else
  begin
    Paint := RoadStrokePaint(Layer);
    Paint.StrokeWidth := Layer.StrokeWidth;
    Result := Paint.GetFillPath(Center);
  end;
  if Result <> nil then Result := Result.Transform(Layer.Transform.Matrix);
end;
procedure StrokeRoad(const Canvas: ISkCanvas; const Path: ISkPath;
  Layer: TVectArtPathLayer; const Paint: ISkPaint);
var Outline: ISkPath;
begin
  if Layer.LineCap = vlcTriangle then begin
    Outline := BuildMapRakuVariableWidthPath(Path, UniformMapRakuStrokeWidthPoints,
      Paint.StrokeWidth, Layer.LineCap, Layer.Vertices);
    Paint.Style := TSkPaintStyle.Fill;
    Canvas.DrawPath(Outline, Paint);
    Paint.Style := TSkPaintStyle.Stroke;
  end else Canvas.DrawPath(Path, Paint);
end;
procedure DrawMapRoad(const Canvas: ISkCanvas; const Path: ISkPath;
  Layer: TVectArtPathLayer; Opacity: Single; Pass: Integer;
  const EdgeClip: ISkPath);
var P: ISkPaint; C, Edge: TAlphaColor; RGB: TColor;
begin
  RGB := ColorToRGB(Layer.StrokeColor);
  C := $FF000000 or (Cardinal(RGB and $FF) shl 16) or
    Cardinal(RGB and $FF00) or (Cardinal(RGB shr 16) and $FF);
  if ((RGB and $FF) + ((RGB shr 8) and $FF) + ((RGB shr 16) and $FF)) > 384 then
    Edge := $FF555555 else Edge := $FFD0D0D0;
  P := RoadStrokePaint(Layer);
  if Pass <> 2 then begin
    Canvas.Save;
    try
    if EdgeClip <> nil then Canvas.ClipPath(EdgeClip, TSkClipOp.Intersect, True);
    P.Color := Edge; P.AlphaF := EnsureRange(Opacity, 0.0, 1.0);
    P.StrokeWidth := Layer.StrokeWidth + 2;
    StrokeRoad(Canvas, Path, Layer, P);
    finally Canvas.Restore end;
  end;
  if Pass <> 1 then begin
    P.Color := C; P.AlphaF := EnsureRange(Opacity, 0.0, 1.0);
    P.StrokeWidth := Layer.StrokeWidth;
    StrokeRoad(Canvas, Path, Layer, P);
  end;
end;
end.
