unit h5u.DAI.OTA.Palette;

interface

uses
  System.JSON;

type
  TDAIPaletteService = class sealed
  public
    class function ListComponents(const AArguments: TJSONObject): TJSONObject; static;
    class function ListImages(const AArguments: TJSONObject): TJSONObject; static;
  end;

implementation

uses
  System.Classes,
  System.Generics.Collections,
  System.NetEncoding,
  System.StrUtils,
  System.SysUtils,
  Winapi.Wincodec,
  Vcl.ActnList,
  Vcl.Graphics,
  Vcl.ImageCollection,
  Vcl.ImgList,
  PaletteAPI,
  ToolsAPI,
  h5u.DAI.OTA.Helpers;

const
  CMaximumPaletteResults = 4096;
  CMaximumPaletteItems = 32768;
  CMaximumPaletteDepth = 64;
  CPreferredIconSize = 32;
  CMaximumIconSize = 128;

type
  TDAIPaletteOptions = record
    Query: string;
    Category: string;
    IncludeUnavailable: Boolean;
    MaximumResults: Integer;
  end;

function ParsePaletteArguments(const AArguments: TJSONObject): TDAIPaletteOptions;
var
  LPair: TJSONPair;
  LValue: TJSONValue;
begin
  Result := Default(TDAIPaletteOptions);
  Result.MaximumResults := 500;
  if not Assigned(AArguments) then
    Exit;
  for LPair in AArguments do
    if (LPair.JsonString.Value <> 'query') and (LPair.JsonString.Value <> 'category') and
      (LPair.JsonString.Value <> 'include_unavailable') and (LPair.JsonString.Value <> 'maximum_results') then
      raise EArgumentException.CreateFmt('Unbekanntes Palettenargument: %s', [LPair.JsonString.Value]);
  LValue := AArguments.GetValue('query');
  if Assigned(LValue) then
  begin
    if not (LValue is TJSONString) then
      raise EArgumentException.Create('query muss eine Zeichenfolge sein.');
    Result.Query := LValue.Value;
  end;
  LValue := AArguments.GetValue('category');
  if Assigned(LValue) then
  begin
    if not (LValue is TJSONString) then
      raise EArgumentException.Create('category muss eine Zeichenfolge sein.');
    Result.Category := LValue.Value;
  end;
  LValue := AArguments.GetValue('include_unavailable');
  if Assigned(LValue) then
  begin
    if not (LValue is TJSONBool) then
      raise EArgumentException.Create('include_unavailable muss ein Boolean sein.');
    Result.IncludeUnavailable := TJSONBool(LValue).AsBoolean;
  end;
  LValue := AArguments.GetValue('maximum_results');
  if Assigned(LValue) then
  begin
    if not (LValue is TJSONNumber) or not TryStrToInt(LValue.Value, Result.MaximumResults) then
      raise EArgumentException.Create('maximum_results muss eine ganze Zahl sein.');
    if (Result.MaximumResults < 1) or (Result.MaximumResults > CMaximumPaletteResults) then
      raise EArgumentOutOfRangeException.Create('maximum_results muss zwischen 1 und 4096 liegen.');
  end;
end;

function PaletteServices(out AImages: TImageCollection; const AReadImages: Boolean): IOTAPaletteServices270;
var
  LServices: IOTAPaletteServices;
  LServices280: IOTAPaletteServices280;
begin
  AImages := nil;
  if Supports(BorlandIDEServices, IOTAPaletteServices, LServices) then
    LServices280 := LServices
  else
    Supports(BorlandIDEServices, IOTAPaletteServices280, LServices280);
  if Assigned(LServices280) then
  begin
    Result := LServices280;
    if AReadImages then
      AImages := LServices280.ImageCollection;
  end
  else if not Supports(BorlandIDEServices, IOTAPaletteServices270, Result) then
    raise EInvalidOperation.Create('Die IDE unterstützt keine öffentliche PaletteAPI.');
  if AReadImages and not Assigned(AImages) then
    raise EInvalidOperation.Create('Die IDE stellt keine Bildsammlung für die Komponentenpalette bereit.');
end;

function IconSizeSupported(const AWidth, AHeight: Integer): Boolean;
begin
  Result := (AWidth > 0) and (AHeight > 0) and (AWidth <= CMaximumIconSize) and (AHeight <= CMaximumIconSize);
end;

function ImagePngJson(const AImage: TWICImage): TJSONObject;
var
  LStream: TMemoryStream;
  LBytes: TBytes;
  LJson: TJSONObject;
begin
  LStream := TMemoryStream.Create;
  try
    AImage.ImageFormat := wifPng;
    AImage.SaveToStream(LStream);
    SetLength(LBytes, LStream.Size);
    LStream.Position := 0;
    LStream.ReadBuffer(LBytes, Length(LBytes));
    LJson := TJSONObject.Create;
    try
      LJson.AddPair('mime_type', 'image/png');
      LJson.AddPair('width', TJSONNumber.Create(AImage.Width));
      LJson.AddPair('height', TJSONNumber.Create(AImage.Height));
      LJson.AddPair('png_base64', TNetEncoding.Base64.EncodeBytesToString(LBytes));
      Result := LJson;
    except
      LJson.Free;
      raise;
    end;
  finally
    LStream.Free;
  end;
end;

function PaletteImage(const AItem: IOTABasePaletteItem; const AImages: TImageCollection): TWICImage;
var
  LIndex: Integer;
  LPainter: INTAPalettePaintIcon280;
  LSource: TWICImage;
begin
  Result := nil;
  LIndex := AItem.ImageIndex;
  if (LIndex < 0) and Supports(AItem, INTAPalettePaintIcon280, LPainter) then
  begin
    LIndex := LPainter.LoadIconFromResource;
    if AImages.IsIndexAvailable(LIndex) then
      AItem.ImageIndex := LIndex;
  end;
  if not AImages.IsIndexAvailable(LIndex) then
    Exit;
  LSource := AImages.GetSourceImage(LIndex, CPreferredIconSize, CPreferredIconSize);
  if not Assigned(LSource) or not IconSizeSupported(LSource.Width, LSource.Height) then
    Exit;
  Result := TWICImage.Create;
  try
    Result.Assign(LSource);
  except
    Result.Free;
    raise;
  end;
end;

function PaletteComponentsJson(const ABaseGroup: IOTAPaletteGroup; const AOptions: TDAIPaletteOptions; const AImages: TImageCollection = nil): TJSONObject;
var
  LComponents: TJSONArray;
  LSeenGroups: TDictionary<Pointer, Boolean>;
  LResult: TJSONObject;
  LItemsExamined: Integer;
  LComponentsExamined: Integer;
  LMatched: Integer;
  LRepeatedGroups: Integer;
  LTraversalTruncated: Boolean;

  procedure VisitGroup(const AGroup: IOTAPaletteGroup; const ACategory: string; const AEnabled, AVisible: Boolean; const ADepth: Integer);
  var
    LCategory: string;
    LComponent: IOTAComponentPaletteItem;
    LCount: Integer;
    LEnabled: Boolean;
    LIdentity: IInterface;
    LImage: TWICImage;
    LIndex: Integer;
    LItem: IOTABasePaletteItem;
    LJson: TJSONObject;
    LSubGroup: IOTAPaletteGroup;
    LVisible: Boolean;
    LClassName: string;
    LDisplayName: string;
    LQualifiedName: string;
    LUnitName: string;
  begin
    if not Assigned(AGroup) then
      Exit;
    if ADepth > CMaximumPaletteDepth then
    begin
      LTraversalTruncated := True;
      Exit;
    end;
    if not Supports(AGroup, IInterface, LIdentity) then
      raise EInvalidOperation.Create('Eine Palettenkategorie liefert keine Interface-Identität.');
    if LSeenGroups.ContainsKey(Pointer(LIdentity)) then
    begin
      Inc(LRepeatedGroups);
      Exit;
    end;
    LSeenGroups.Add(Pointer(LIdentity), True);
    LCount := AGroup.Count;
    for LIndex := 0 to LCount - 1 do
    begin
      if Assigned(AImages) and (LMatched > AOptions.MaximumResults) then
        Exit;
      if LItemsExamined >= CMaximumPaletteItems then
      begin
        LTraversalTruncated := True;
        Exit;
      end;
      Inc(LItemsExamined);
      LItem := AGroup.Items[LIndex];
      if not Assigned(LItem) then
        Continue;
      LEnabled := AEnabled and LItem.Enabled;
      LVisible := AVisible and LItem.Visible;
      if Supports(LItem, IOTAPaletteGroup, LSubGroup) then
      begin
        LCategory := ACategory;
        if LCategory <> '' then
          LCategory := LCategory + '/';
        LCategory := LCategory + LSubGroup.Name;
        VisitGroup(LSubGroup, LCategory, LEnabled, LVisible, ADepth + 1);
        Continue;
      end;
      // Wizards, snippets and templates without a component interface are not components.
      if not Supports(LItem, IOTAComponentPaletteItem, LComponent) then
        Continue;
      Inc(LComponentsExamined);
      if not AOptions.IncludeUnavailable and not (LEnabled and LVisible) then
        Continue;
      LClassName := LComponent.ClassName;
      LDisplayName := LComponent.Name;
      LUnitName := LComponent.UnitName;
      LQualifiedName := LClassName;
      if (LUnitName <> '') and (LClassName <> '') then
        LQualifiedName := LUnitName + '.' + LClassName;
      if (AOptions.Query <> '') and not ContainsText(LQualifiedName, AOptions.Query) and
        not ContainsText(LDisplayName, AOptions.Query) then
        Continue;
      if (AOptions.Category <> '') and not ContainsText(ACategory, AOptions.Category) then
        Continue;
      if Assigned(AImages) then
      begin
        LImage := PaletteImage(LItem, AImages);
        if not Assigned(LImage) then
          Continue;
        try
          Inc(LMatched);
          if LComponents.Count >= AOptions.MaximumResults then
            Exit;
          LJson := ImagePngJson(LImage);
        finally
          LImage.Free;
        end;
      end
      else
      begin
        Inc(LMatched);
        if LComponents.Count >= AOptions.MaximumResults then
          Continue;
        LJson := TJSONObject.Create;
      end;
      LComponents.AddElement(LJson);
      LJson.AddPair('class_name', LClassName);
      LJson.AddPair('display_name', LDisplayName);
      LJson.AddPair('unit_name', LUnitName);
      LJson.AddPair('qualified_name', LQualifiedName);
      LJson.AddPair('palette_id', LItem.IDString);
      LJson.AddPair('hint', LItem.HintText);
      LJson.AddPair('help_name', LItem.HelpName);
      LJson.AddPair('package_name', LComponent.PackageName);
      LJson.AddPair('category', ACategory);
      LJson.AddPair('enabled', TJSONBool.Create(LEnabled));
      LJson.AddPair('visible', TJSONBool.Create(LVisible));
      LJson.AddPair('item_enabled', TJSONBool.Create(LItem.Enabled));
      LJson.AddPair('item_visible', TJSONBool.Create(LItem.Visible));
    end;
  end;

begin
  if not Assigned(ABaseGroup) then
    raise EInvalidOperation.Create('Die IDE stellt keine Komponentenpalette bereit.');
  LResult := TJSONObject.Create;
  LSeenGroups := nil;
  try
    try
      LSeenGroups := TDictionary<Pointer, Boolean>.Create;
      LComponents := TJSONArray.Create;
      if Assigned(AImages) then
      begin
        LResult.AddPair('images', LComponents);
        LResult.AddPair('source', 'palette');
      end
      else
        LResult.AddPair('components', LComponents);
      LItemsExamined := 0;
      LComponentsExamined := 0;
      LMatched := 0;
      LRepeatedGroups := 0;
      LTraversalTruncated := False;
      // The abstract base group is not a visible category; availability begins with its children.
      VisitGroup(ABaseGroup, '', True, True, 0);
      LResult.AddPair('count', TJSONNumber.Create(LComponents.Count));
      LResult.AddPair('total_examined', TJSONNumber.Create(LComponentsExamined));
      if not Assigned(AImages) then
        LResult.AddPair('matched_count', TJSONNumber.Create(LMatched));
      LResult.AddPair('palette_items_examined', TJSONNumber.Create(LItemsExamined));
      LResult.AddPair('repeated_groups_skipped', TJSONNumber.Create(LRepeatedGroups));
      LResult.AddPair('truncated', TJSONBool.Create(LTraversalTruncated or (LMatched > LComponents.Count)));
      LResult.AddPair('traversal_truncated', TJSONBool.Create(LTraversalTruncated));
      LResult.AddPair('query', AOptions.Query);
      LResult.AddPair('category', AOptions.Category);
      LResult.AddPair('include_unavailable', TJSONBool.Create(AOptions.IncludeUnavailable));
      LResult.AddPair('maximum_results', TJSONNumber.Create(AOptions.MaximumResults));
      LResult.AddPair('context_note', 'Die Verfügbarkeit entspricht dem aktuellen IDE-/Designer-Kontext. ' +
        'enabled und visible berücksichtigen auch die übergeordneten Kategorien; ' +
        'item_enabled und item_visible sind die eigenen Palettenwerte. ' +
        'query und category sind wörtliche Teilstringsuchen ohne Groß-/Kleinschreibung. ' +
        'total_examined zählt untersuchte Komponenten, matched_count die Treffer vor dem Ergebnislimit.');
      Result := LResult;
    except
      LResult.Free;
      raise;
    end;
  finally
    LSeenGroups.Free;
  end;
end;

class function TDAIPaletteService.ListComponents(const AArguments: TJSONObject): TJSONObject;
var
  LOptions: TDAIPaletteOptions;
  LResult: TJSONObject;
begin
  LOptions := ParsePaletteArguments(AArguments);
  LResult := nil;
  TDAIOTA.RunOnMainThread(
    procedure
    var
      LUnusedImages: TImageCollection;
    begin
      LResult := PaletteComponentsJson(PaletteServices(LUnusedImages, False).BaseGroup, LOptions);
    end);
  Result := LResult;
end;

function ActionImage(const AAction: TCustomAction): TWICImage;
var
  LImages: TCustomImageList;
  LIndex: Integer;
  LIcon: TIcon;
  LBitmap: IWICBitmap;
  LImage: TWICImage;
begin
  Result := nil;
  LImages := AAction.Images;
  LIndex := AAction.ImageIndex;
  if not Assigned(LImages) or (LIndex < 0) or (LIndex >= LImages.Count) or
    not IconSizeSupported(LImages.Width, LImages.Height) then
    Exit;
  LIcon := TIcon.Create;
  try
    LImages.GetIcon(LIndex, LIcon, dsTransparent, itImage);
    if LIcon.Empty then
      Exit;
    LImage := TWICImage.Create;
    try
      if TWICImage.ImagingFactory.CreateBitmapFromHICON(LIcon.Handle, LBitmap) <> 0 then
        Exit;
      LImage.Handle := LBitmap;
      Result := LImage;
      LImage := nil;
    finally
      LImage.Free;
    end;
  finally
    LIcon.Free;
  end;
end;

function ActionImagesJson(const AOptions: TDAIPaletteOptions): TJSONObject;
var
  LServices: INTAServices;
  LActions: TCustomActionList;
  LIndex: Integer;
  LAction: TCustomAction;
  LSourceImage: TWICImage;
  LItems: TJSONArray;
  LItem: TJSONObject;
  LTruncated: Boolean;
  LResult: TJSONObject;
begin
  if not Supports(BorlandIDEServices, INTAServices, LServices) then
    raise EInvalidOperation.Create('Die IDE stellt keine Aktionsliste bereit.');
  LActions := LServices.ActionList;
  if not Assigned(LActions) then
    raise EInvalidOperation.Create('Die IDE stellt keine Aktionsliste bereit.');
  LResult := TJSONObject.Create;
  try
    LItems := TJSONArray.Create;
    LResult.AddPair('images', LItems);
    LTruncated := False;
    for LIndex := 0 to LActions.ActionCount - 1 do
    begin
      if not (LActions.Actions[LIndex] is TCustomAction) then
        Continue;
      LAction := TCustomAction(LActions.Actions[LIndex]);
      if (AOptions.Query <> '') and not ContainsText(LAction.Name, AOptions.Query) and
        not ContainsText(LAction.Caption, AOptions.Query) then
        Continue;
      LSourceImage := ActionImage(LAction);
      if not Assigned(LSourceImage) then
        Continue;
      try
        if LItems.Count >= AOptions.MaximumResults then
        begin
          LTruncated := True;
          Break;
        end;
        LItem := ImagePngJson(LSourceImage);
      finally
        LSourceImage.Free;
      end;
      LItems.AddElement(LItem);
      LItem.AddPair('action_name', LAction.Name);
      LItem.AddPair('display_name', LAction.Caption);
      LItem.AddPair('category', LAction.Category);
      LItem.AddPair('hint', LAction.Hint);
    end;
    LResult.AddPair('source', 'actions');
    LResult.AddPair('count', TJSONNumber.Create(LItems.Count));
    LResult.AddPair('truncated', TJSONBool.Create(LTruncated));
    Result := LResult;
  except
    LResult.Free;
    raise;
  end;
end;

class function TDAIPaletteService.ListImages(const AArguments: TJSONObject): TJSONObject;
var
  LSource: string;
  LOptions: TDAIPaletteOptions;
  LResult: TJSONObject;
begin
  LSource := AArguments.GetValue<string>('source');
  LOptions := Default(TDAIPaletteOptions);
  LOptions.Query := AArguments.GetValue<string>('query', '');
  LOptions.IncludeUnavailable := True;
  LOptions.MaximumResults := AArguments.GetValue<Integer>('maximum_results', 10);
  LResult := nil;
  TDAIOTA.RunOnMainThread(
    procedure
    var
      LServices: IOTAPaletteServices270;
      LImages: TImageCollection;
    begin
      if LSource = 'palette' then
      begin
        LServices := PaletteServices(LImages, True);
        LResult := PaletteComponentsJson(LServices.BaseGroup, LOptions, LImages);
      end
      else
        LResult := ActionImagesJson(LOptions);
    end);
  Result := LResult;
end;

end.
