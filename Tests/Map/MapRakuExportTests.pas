// SVGを再描画し、記号・文字・図形・画像とグループ合成の欠落を検出する。
unit MapRakuExportTests;
interface
procedure CheckSvgObjects;
implementation
uses System.SysUtils, System.Types, System.IOUtils, System.Skia,
  System.UITypes, System.Math, System.NetEncoding, Vcl.Graphics,
  MapRakuDocument, MapRakuDocumentJson, MapRakuRenderer, MapRakuExport,
  MapRakuSymbols, MapRakuFilters, MapRakuPaintStyles, MapRakuTextureStyle,
  MapRakuLayerGeometry, MapRakuTestSupport;

procedure VerifyOutputs(D: TVectArtDocument; const LabelText: string;
  RasterExpected: Boolean = False);
var Screen, Exported: TVectArtRenderBuffer; Svg: ISkSVGDOM;
  Surface: ISkSurface; Image: ISkImage; Info: TSkImageInfo;
  Before, Source: string; RenderScale: Integer;
  procedure Compare(const FormatName: string);
  var I, X, Y, DX, DY, Visible, Missing, Changed: Integer;
    A, B: TVectArtRgbaPixel; Interior, Present: Boolean;
    function SamePixel(const P,Q: TVectArtRgbaPixel): Boolean;
    begin
      Result:=(Abs(Integer(P.A)-Q.A)<=16) and
        ((P.A<=32) or (Q.A<=32) or
          ((Abs(Integer(P.R)-Q.R)<=24) and
           (Abs(Integer(P.G)-Q.G)<=24) and
           (Abs(Integer(P.B)-Q.B)<=24)));
    end;
  begin
    Visible:=0; Missing:=0; Changed:=0;
    for I:=0 to Screen.PixelCount-1 do begin
      A:=Screen.Pixels[I]; B:=Exported.Pixels[I];
      Interior:=True; Present:=B.A>=16;
      // 字形のアンチエイリアス境界は存在を、平坦な内部は色とアルファを比較する。
      if not SamePixel(A,B) then begin
        X:=I mod Screen.Width; Y:=I div Screen.Width;
        for DY:=Max(0,Y-1) to Min(Screen.Height-1,Y+1) do
          for DX:=Max(0,X-1) to Min(Screen.Width-1,X+1) do begin
            Interior:=Interior and SamePixel(A,Screen.Pixels[DY*Screen.Width+DX]);
            B:=Exported.Pixels[DY*Screen.Width+DX];
            Present:=Present or (B.A>=16);
          end;
        if Interior then Inc(Changed);
      end;
      if A.A>32 then begin Inc(Visible); if not Present then Inc(Missing) end;
    end;
    if Changed>Max(8,Visible div 20) then begin
      TSkImage.MakeRasterCopy(Info,Screen.Data,Screen.Stride).EncodeToFile(
        'TestOutput/svg-objects-screen.png',TSkEncodedImageFormat.PNG);
      TSkImage.MakeRasterCopy(Info,Exported.Data,Exported.Stride).EncodeToFile(
        'TestOutput/svg-objects-rendered.png',TSkEncodedImageFormat.PNG);
    end;
    Check(Visible>20,LabelText+': reference must contain an object');
    Check(Missing<=Max(2,Visible div 100),
      LabelText+' '+FormatName+': object pixels missing');
    Check(Changed<=Max(8,Visible div 20),
      Format('%s %s: appearance differs from screen (%d/%d)',
        [LabelText,FormatName,Changed,Visible]));
  end;
begin
  Screen:=TVectArtRenderBuffer.Create; Exported:=TVectArtRenderBuffer.Create;
  try
    Before:=SerializeVectArtDocument(D);
    // 字形を十分な大きさで比較し、低解像度のヒンティング差を除く。
    if RasterExpected then RenderScale:=1 else RenderScale:=3;
    RenderVectArtDocument(D,Screen,200*RenderScale,160*RenderScale);
    Exported.SetSize(Screen.Width,Screen.Height);
    Info:=TSkImageInfo.Create(Screen.Width,Screen.Height,TSkColorType.RGBA8888,TSkAlphaType.Unpremul);
    ExportMapSvg(D,'TestOutput/svg-objects.svg');
    Source:=TFile.ReadAllText('TestOutput/svg-objects.svg',TEncoding.UTF8);
    Check(not Source.Contains('<text'),LabelText+': text must be paths');
    if not RasterExpected then
      Check(not Source.Contains('<image'),LabelText+': ordinary objects must remain vectors')
    else Check(Source.Contains('<image'),LabelText+': image must be embedded');
    Svg:=TSkSVGDOM.MakeFromFile('TestOutput/svg-objects.svg');
    Check(Svg<>nil,LabelText+': SVG must parse');
    Surface:=TSkSurface.MakeRaster(Screen.Width,Screen.Height);
    Surface.Canvas.Clear(TAlphaColorRec.Null);
    Surface.Canvas.Scale(RenderScale,RenderScale);
    Svg.Render(Surface.Canvas);
    Check(Surface.ReadPixels(Info,Exported.Data,Exported.Stride),'SVG pixels');
    Compare('SVG');
    RenderVectArtDocument(D,Screen,200,160); Exported.SetSize(200,160);
    Info:=TSkImageInfo.Create(200,160,TSkColorType.RGBA8888,TSkAlphaType.Unpremul);
    ExportMapPng(D,'TestOutput/svg-objects.png');
    Image:=TSkImage.MakeFromEncodedFile('TestOutput/svg-objects.png');
    Check(Image.ReadPixels(Info,Exported.Data,Exported.Stride),'PNG pixels');
    Compare('PNG');
    Check(SerializeVectArtDocument(D)=Before,LabelText+': export must not change document');
  finally Exported.Free; Screen.Free end;
end;

procedure CheckExportBackgrounds;
const Colors: array[0..3] of TColor = (clWhite,clBlack,$0080CC40,$0033167E);
var D: TVectArtDocument; G: TMapRakuGroupLayer;
  Buffer: TVectArtRenderBuffer; Svg: ISkSVGDOM; Surface: ISkSurface;
  Image: ISkImage; Info: TSkImageInfo; I: Integer; C: TColor;
  Pixel: TVectArtRgbaPixel; Before: string;
begin
  D:=TVectArtDocument.Create; Buffer:=TVectArtRenderBuffer.Create;
  try
    D.SetCanvasSize(128,96); Buffer.SetSize(128,96);
    D.InsertLayer(1,TVectArtRectangleLayer.Create('白い図形',RectF(-30,-12,-10,12),clWhite));
    G:=TMapRakuGroupLayer.Create('半透明'); G.Opacity:=0.5;
    G.AddChild(TVectArtRectangleLayer.Create('赤い図形',RectF(10,-12,30,12),clRed));
    D.InsertLayer(2,G);
    Info:=TSkImageInfo.Create(128,96,TSkColorType.RGBA8888,TSkAlphaType.Unpremul);
    for I:=0 to 7 do begin
      D.CanvasLayer.BackgroundColor:=Colors[I mod 4];
      D.CanvasLayer.Transparent:=I>=4;
      Before:=SerializeVectArtDocument(D);
      ExportMapSvg(D,'TestOutput/export-background.svg');
      Svg:=TSkSVGDOM.MakeFromFile('TestOutput/export-background.svg');
      Surface:=TSkSurface.MakeRaster(128,96); Surface.Canvas.Clear(TAlphaColorRec.Null);
      Svg.Render(Surface.Canvas);
      Check(Surface.ReadPixels(Info,Buffer.Data,Buffer.Stride),'Background SVG pixels');
      Check(Buffer.Pixels[4*128+4].A=0,'SVG must always omit the canvas background');
      Pixel:=Buffer.Pixels[48*128+44];
      Check((Pixel.A=255) and (Pixel.R=255) and (Pixel.G=255) and (Pixel.B=255),
        'SVG must preserve white objects');
      Pixel:=Buffer.Pixels[48*128+84];
      Check((Abs(Integer(Pixel.A)-128)<=1) and (Pixel.R=255) and (Pixel.G=0),
        'SVG rasterized groups must retain transparency without the canvas background');
      ExportMapPng(D,'TestOutput/export-background.png');
      // 次のケースで同名へ出力できるよう、入力ファイルを保持しない。
      Image:=TSkImage.MakeFromEncoded(TFile.ReadAllBytes('TestOutput/export-background.png'));
      Check(Image.ReadPixels(Info,Buffer.Data,Buffer.Stride),'Background PNG pixels');
      Pixel:=Buffer.Pixels[4*128+4];
      if D.CanvasLayer.Transparent then Check(Pixel.A=0,'PNG transparent canvas')
      else begin
        C:=ColorToRGB(D.CanvasLayer.BackgroundColor);
        Check((Pixel.A=255) and (Pixel.R=(C and $FF)) and
          (Pixel.G=((C shr 8) and $FF)) and (Pixel.B=((C shr 16) and $FF)),
          Format('PNG canvas background case %d color %.6x, got RGBA %d,%d,%d,%d',
            [I,C,Pixel.R,Pixel.G,Pixel.B,Pixel.A]));
      end;
      Check(SerializeVectArtDocument(D)=Before,'Export must preserve canvas settings');
    end;
  finally Buffer.Free; D.Free end;
  Writeln('PASS SVG excludes canvas backgrounds, white objects/opacity preserved, PNG settings unchanged');
end;

procedure CheckSvgObjects;
var D: TVectArtDocument; G, Nested: TMapRakuGroupLayer;
  L: TVectArtLayer; I: Integer; S: ISkSurface; P: ISkPaint;
  Points: TVectArtImagePoints; Shadow: TMapRakuShadowFilter;
  Style: TMapRakuPaintStyle; Texture: TMapRakuTextureStyle;
  ImageData: TBytes; Data: TVectArtPathData; Path: TVectArtPathLayer;
begin
  S:=TSkSurface.MakeRaster(4,4); S.Canvas.Clear(TAlphaColorRec.Lime);
  P:=TSkPaint.Create; P.Color:=TAlphaColorRec.Red;
  S.Canvas.DrawRect(RectF(0,0,2,2),P);
  ImageData:=S.MakeImageSnapshot.Encode(TSkEncodedImageFormat.PNG);
  for I:=0 to 26 do begin
    D:=TVectArtDocument.Create;
    try
      D.SetCanvasSize(200,160); D.CanvasLayer.Transparent:=True;
      if I<12 then L:=CreateMapSymbol(I,MapSymbolDefaultLabel(I))
      else case I of
        12: L:=TMapRakuTextLayer.Create('文字',RectF(-65,-20,65,20),
          '駅前 ABC','Yu Gothic UI',24,0,clBlue);
        13: L:=TVectArtRectangleLayer.Create('建物',RectF(-50,-30,50,30),clGreen);
        14: L:=TMapRakuEllipseLayer.Create('池',RectF(-50,-30,50,30),clAqua);
        15: begin
          G:=TMapRakuGroupLayer.Create('半透明の入れ子'); G.Opacity:=0.5;
          Nested:=TMapRakuGroupLayer.Create('内側'); Nested.Opacity:=0.8;
          Nested.AddChild(TVectArtRectangleLayer.Create('赤',RectF(-50,-30,15,30),clRed));
          Nested.AddChild(TVectArtRectangleLayer.Create('青',RectF(-15,-30,50,30),clBlue));
          G.AddChild(Nested); L:=G;
        end;
        16: begin
          Points[0]:=PointF(-40,-30); Points[1]:=PointF(40,-30);
          Points[2]:=PointF(40,30); Points[3]:=PointF(-40,30);
          L:=TVectArtImageLayer.Create('画像',ImageData,Points,visImage);
        end;
        17..24: begin
          L:=TVectArtRectangleLayer.Create('塗り',RectF(-50,-30,50,30),clRed);
          Style:=L.PaintStyle;
          if I<=22 then begin
            Style.PrepareLinearGradient(clRed); Style.Kind:=slpkGradient;
            Style.GradientKind:=TMapRakuGradientKind(I-17);
            Style.GradientEndColor:=clBlue;
          end
          else if I=23 then begin Style.PreparePattern; Style.Kind:=slpkPattern end
          else begin
            Texture:=TMapRakuTextureStyle.DefaultStyle;
            Texture.Data:=TNetEncoding.Base64.EncodeBytesToString(ImageData);
            Texture.Fit:=sltfStretch; Style.Texture:=Texture; Style.Kind:=slpkTexture;
          end;
          L.PaintStyle:=Style;
        end;
        25: begin
          Data:=Road('',PointF(-65,-30),PointF(65,30));
          Path:=TVectArtPathLayer.Create('通常線',Data.Vertices,False);
          Path.StrokeColor:=clFuchsia; Path.StrokeWidth:=7; L:=Path;
        end;
      else
        G:=TMapRakuGroupLayer.Create('入れ子の記号');
        G.AddChild(CreateMapSymbol(0,'駅前'));
        L:=TVectArtRectangleLayer.Create('非表示',RectF(-90,-60,90,60),clRed);
        L.Visible:=False; G.AddChild(L);
        RotateMapRakuLayer(G,PointF(0,0),15);
        TranslateMapRakuLayer(G,8,-4); L:=G;
      end;
      D.InsertLayer(1,L);
      VerifyOutputs(D,'Object '+IntToStr(I),I in [15..24]);
      if I in [0,13] then begin
        Shadow:=TMapRakuShadowFilter.Create;
        Shadow.OffsetX:=7; Shadow.OffsetY:=5; Shadow.BlurRadius:=2;
        L.AddFilter(Shadow);
        VerifyOutputs(D,'Filtered object '+IntToStr(I),True);
      end;
    finally D.Free end;
  end;
  D:=TVectArtDocument.Create;
  try
    D.SetCanvasSize(200,160); D.CanvasLayer.Transparent:=True;
    D.InsertPath(1,Road('road',PointF(-80,30),PointF(80,30)));
    D.InsertPath(2,Road('jr',PointF(-80,-30),PointF(80,-30)));
    L:=TVectArtRectangleLayer.Create('建物',RectF(20,10,55,45),clGreen);
    D.InsertLayer(3,L);
    G:=CreateMapSymbol(0,'駅前'); TranslateMapRakuLayer(G,0,-30);
    D.InsertLayer(4,G);
    VerifyOutputs(D,'Mixed map');
  finally D.Free end;
  CheckExportBackgrounds;
  Writeln('PASS SVG/PNG symbols, text, shapes, images, gradients, patterns, nested opacity/filter groups and mixed maps');
end;
end.
