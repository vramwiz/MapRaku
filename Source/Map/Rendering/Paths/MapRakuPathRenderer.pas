// 共通経路から地図要素別の描画へ振り分ける。通常Pathは元の描画へ戻す。
unit MapRakuPathRenderer;
interface
uses System.Skia, MapRakuDocument;
function DrawMapPath(const Canvas: ISkCanvas; const Path: ISkPath;
  Layer: TVectArtPathLayer; Settings: TVectArtCanvasLayer;
  Opacity: Single; Pass: Integer; const EdgeClip: ISkPath = nil): Boolean;
implementation
uses MapRakuRoadRenderer, MapRakuRailRenderer, MapRakuRiverRenderer,
  MapRakuStairRenderer;
function DrawMapPath(const Canvas: ISkCanvas; const Path: ISkPath;
  Layer: TVectArtPathLayer; Settings: TVectArtCanvasLayer;
  Opacity: Single; Pass: Integer; const EdgeClip: ISkPath): Boolean;
begin
  Result := Layer.MapElement <> '';
  if (Layer.MapElement = 'road') or (Layer.MapElement = 'route') then
    DrawMapRoad(Canvas, Path, Layer, Opacity, Pass, EdgeClip)
  else if Pass <> 1 then begin
    if (Layer.MapElement = 'jr') or (Layer.MapElement = 'rail') then
      DrawMapRail(Canvas, Path, Layer, Settings, Opacity)
    else if Layer.MapElement = 'river' then DrawMapRiver(Canvas, Path, Layer, Opacity);
    if (Layer.MapElement='stairs-up') or (Layer.MapElement='stairs-down') then
      DrawMapStairs(Canvas,Path,Layer,Opacity);
    if Layer.MapElement='pedestrian-bridge' then
      DrawPedestrianBridge(Canvas,Path,Layer,Opacity);
  end;
end;
end.
