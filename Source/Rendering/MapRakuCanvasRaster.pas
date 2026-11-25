// SVGで直接表せない合成・効果だけを共通描画の透過画像として埋め込む。
unit MapRakuCanvasRaster;
interface
uses System.Skia, System.Types, MapRakuDocument, MapRakuRenderBuffer;
function MapRakuLayerHasActiveFilter(Layer: TVectArtLayer): Boolean;
function MapRakuCanvasNeedsRaster(Layer: TVectArtLayer): Boolean;
procedure DrawMapRakuBufferToCanvas(const Canvas: ISkCanvas;
  Buffer: TVectArtRenderBuffer; const Bounds: TRectF);
implementation
uses System.Math, MapRakuPaintStyles;

function MapRakuLayerHasActiveFilter(Layer: TVectArtLayer): Boolean;
var I: Integer;
begin
  for I:=0 to Layer.FilterCount-1 do
    if Layer.Filters[I].Enabled then Exit(True);
  Result:=False;
end;

function MapRakuCanvasNeedsRaster(Layer: TVectArtLayer): Boolean;
begin
  // グループのアルファを子ごとに掛けると、重なる部分だけ濃くなる。
  Result:=(Layer is TMapRakuGroupLayer) and (Layer.Opacity<>1);
  if MapRakuLayerHasActiveFilter(Layer) then Exit(True);
  if Layer is TMapRakuGroupLayer then Exit;
  // 使用中のSVGCanvasは線形グラデーションを含むシェーダーを出力できない。
  Result:=Result or (Layer.PaintStyle.Kind<>slpkSolid);
end;

procedure DrawMapRakuBufferToCanvas(const Canvas: ISkCanvas;
  Buffer: TVectArtRenderBuffer; const Bounds: TRectF);
var X,Y,L,T,R,B: Integer; Info: TSkImageInfo; Image: ISkImage;
  Dest: TRectF;
begin
  // 透明な余白を除き、地図全体を画像化せず対象オブジェクトだけを保持する。
  L:=Buffer.Width; T:=Buffer.Height; R:=0; B:=0;
  for Y:=0 to Buffer.Height-1 do
    for X:=0 to Buffer.Width-1 do
      if Buffer.Pixels[Y*Buffer.Width+X].A<>0 then begin
        L:=Min(L,X); T:=Min(T,Y); R:=Max(R,X+1); B:=Max(B,Y+1);
      end;
  if (R<=L) or (B<=T) then Exit;
  Info:=TSkImageInfo.Create(R-L,B-T,TSkColorType.RGBA8888,TSkAlphaType.Unpremul);
  Image:=TSkImage.MakeRasterCopy(Info,@Buffer.Pixels[T*Buffer.Width+L],Buffer.Stride);
  Dest:=RectF(Bounds.Left+L*Bounds.Width/Buffer.Width,
    Bounds.Top+T*Bounds.Height/Buffer.Height,
    Bounds.Left+R*Bounds.Width/Buffer.Width,
    Bounds.Top+B*Bounds.Height/Buffer.Height);
  Canvas.DrawImageRect(Image,Dest);
end;
end.
