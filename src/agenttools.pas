//-----------------------------------------------------------------------------------
//  OllamaKit Package © 2026 by Alexander Tverskoy
//  Licensed under the MIT License
//  You may obtain a copy of the License at https://opensource.org/licenses/MIT
//-----------------------------------------------------------------------------------

unit AgentTools;

{$mode objfpc}{$H+}

interface

uses
  Classes,
  SysUtils,
  Math,
  RegExpr,
  Masks,
  FileUtil,
  LazFileUtils,
  fpjson,
  jsonparser,
  Network,
  OllamaUtils,
  OllamaConsts,
  StringHelper,
  OSUtils;

type
  {%Region -fold Event handlers }

  TAgentToolExecuteEvent = procedure(Sender: TObject; const AArgsJson: string; var AResult: string) of object;
  TAgentToolBuiltInEvent = function(AKind: TAgentToolKind; AArgs: TJSONObject): string of object; // Executes a resolved built-in tool
  TAgentToolUnknownEvent = function(const AName: string): string of object; // Builds an error for an unknown tool
  TAgentToolLogEvent = procedure(const AText: string; const ARole: string) of object;
  TAgentToolExecCommandEvent = function(const ACommand, AShell: string; ATimeoutMs: integer): string of object;
  TAgentToolCancelledEvent = function: boolean of object;
  TAgentToolAskUserEvent = procedure(Sender: TObject; const AQuestion: string; var AAnswer: string; var AAllow: boolean) of object;
  TAgentToolSuggestInputEvent = procedure(Sender: TObject; const AText: string) of object;
  TAgentToolPlanEvent = function(AKind: TAgentToolKind; AArgs: TJSONObject): string of object;

  {%EndRegion}

  // Forward declarations
  TAgentToolClass = class of TAgentTool;

  { Common metadata and settings for an agent tool }
  TAgentTool = class(TCollectionItem)
  private
    FName: string;
    FDescription: string;
    FParametersJson: string;
    FKind: TAgentToolKind;
    FFeature: TAgentFeature;
    FParallelSafe: boolean;
  public
    property Kind: TAgentToolKind read FKind write FKind;
    property Feature: TAgentFeature read FFeature write FFeature;
    property ParallelSafe: boolean read FParallelSafe write FParallelSafe;
  published
    property Name: string read FName write FName;
    property Description: string read FDescription write FDescription;
    property ParametersJson: string read FParametersJson write FParametersJson;
  end;

  { File operation tool }
  TAgentFileTool = class(TAgentTool);

  { Shell command tool }
  TAgentExecTool = class(TAgentTool);

  { Git operation tool }
  TAgentGitTool = class(TAgentTool);

  { Interactive user question tool }
  TAgentInteractiveTool = class(TAgentTool);

  { Agent completion signal tool }
  TAgentFinishTool = class(TAgentTool);

  { Plan management tool }
  TAgentPlanTool = class(TAgentTool);

  { Web access options used by web_fetch and web_search tools }
  TAgentWebOptions = class(TPersistent)
  private
    FSearchUrl: string;
    FUserAgent: string;
    FRequestTimeout: integer;
    FMaxResponseBytes: integer;
    FStripHtml: boolean;
    FBlockLocalhost: boolean;
    FBlockPrivateIPs: boolean;
    FAllowedHosts: TStringList;
    FOnChange: TNotifyEvent;
    FUpdating: boolean;
    procedure SetSearchUrl(const AValue: string);
    procedure SetUserAgent(const AValue: string);
    procedure SetRequestTimeout(AValue: integer);
    procedure SetMaxResponseBytes(AValue: integer);
    procedure SetStripHtml(AValue: boolean);
    procedure SetBlockLocalhost(AValue: boolean);
    procedure SetBlockPrivateIPs(AValue: boolean);
    procedure SetAllowedHosts(const AValue: TStringList);
    procedure Changed;
    procedure AllowedHostsChanged(Sender: TObject);
  public
    constructor Create;
    destructor Destroy; override;
    procedure Assign(Source: TPersistent); override;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  published
    // URL template for web_search, {query} is replaced with url-encoded text
    property SearchUrl: string read FSearchUrl write SetSearchUrl;
    // User-Agent header sent with requests, use browser UA to avoid bot blocking
    property UserAgent: string read FUserAgent write SetUserAgent;
    // Timeout in milliseconds for each web request
    property RequestTimeout: integer read FRequestTimeout write SetRequestTimeout default 15000;
    // Maximum response body size in bytes, longer bodies are truncated
    property MaxResponseBytes: integer read FMaxResponseBytes write SetMaxResponseBytes default 65536;
    // Strip HTML tags and entities before returning content to the model
    property StripHtml: boolean read FStripHtml write SetStripHtml default True;
    // Block localhost, 127.0.0.1 and ::1 addresses
    property BlockLocalhost: boolean read FBlockLocalhost write SetBlockLocalhost default True;
    // Block RFC1918 and link-local private IPv4 addresses
    property BlockPrivateIPs: boolean read FBlockPrivateIPs write SetBlockPrivateIPs default True;
    // Host whitelist, when empty any host is allowed subject to blocks above
    property AllowedHosts: TStringList read FAllowedHosts write SetAllowedHosts;
  end;

  { Persistent options for Agent Skills web tools }
  TAgentSkillsOptions = class(TPersistent)
  private
    FSearchUrl: string;
    FDownloadUrl: string;
    FUserAgent: string;
    FRequestTimeout: integer;
    FMaxResponseBytes: integer;
    FSearchLimit: integer;
    FDetailedSearch: boolean;
    FOnChange: TNotifyEvent;
    FUpdating: boolean;
    procedure SetSearchUrl(const AValue: string);
    procedure SetDownloadUrl(const AValue: string);
    procedure SetUserAgent(const AValue: string);
    procedure SetRequestTimeout(AValue: integer);
    procedure SetMaxResponseBytes(AValue: integer);
    procedure SetSearchLimit(AValue: integer);
    procedure SetDetailedSearch(AValue: boolean);
    procedure Changed;
  public
    constructor Create;
    procedure Assign(Source: TPersistent); override;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  published
    // URL template for skill search, supports {query} and {limit}
    property SearchUrl: string read FSearchUrl write SetSearchUrl;
    // URL template for downloading, supports {owner}, {repository} and {skill}
    property DownloadUrl: string read FDownloadUrl write SetDownloadUrl;
    // User-Agent header sent with requests
    property UserAgent: string read FUserAgent write SetUserAgent;
    // Timeout in milliseconds
    property RequestTimeout: integer read FRequestTimeout write SetRequestTimeout default 15000;
    // Maximum HTTP response size in bytes
    property MaxResponseBytes: integer read FMaxResponseBytes write SetMaxResponseBytes default 65536;
    // Maximum number of search results
    property SearchLimit: integer read FSearchLimit write SetSearchLimit default 10;
    // Fetch skill descriptions during search
    property DetailedSearch: boolean read FDetailedSearch write SetDetailedSearch default True;
  end;

  { Web access tool }
  TAgentWebTool = class(TAgentTool);

  { Agent Skills tool }
  TAgentSkillTool = class(TAgentTool);

  { Skills management and skills.sh integration }
  TAgentSkillsManager = class
  private
    FPath: string;
    FOptions: TAgentSkillsOptions;

    function IsValidSkillName(const AName: string): boolean;
    function IsValidSourceSegment(const AValue: string): boolean;
    function SkillDirectory(const AName: string): string;
    function ReadSkillMetadata(const AFileName: string; out AName, ADescription: string): boolean;
    function ReadSkillDescription(const AID: string): string;
    function ReadResource(const AName, AResource: string; out AContent, AError: string): boolean;
    function HttpGet(const AUrl: string; out AContent, AError: string): boolean;
  public
    constructor Create(const APath: string = string.Empty);
    destructor Destroy; override;

    function Catalog: string;
    function GetSkill(const AName, AResource: string; out AContent, AError: string): boolean;
    function CreateSkill(const AName: string; out AError: string): boolean;
    function SetSkill(const AName, AContent: string; out AError: string): boolean;
    function RemoveSkill(const AName: string; out AError: string): boolean;
    function Search(const AQuery: string; out AError: string): string;
    function Fetch(const AID: string; out AError: string): string;

    property Path: string read FPath write FPath;
    property Options: TAgentSkillsOptions read FOptions;
  end;

  { Delivers an AskUser callback on the main thread }
  TAgentToolAskUserCall = class
  public
    Handler: TAgentToolAskUserEvent;
    Sender: TObject;
    Question: string;
    Answer: string;
    Allow: boolean;
    procedure Invoke;
  end;

  { Delivers a suggested input callback on the main thread }
  TAgentToolSuggestInputCall = class
  public
    Handler: TAgentToolSuggestInputEvent;
    Sender: TObject;
    Text: string;
    procedure Invoke;
  end;

  { User-defined tool }
  TAgentUserTool = class(TAgentTool)
  private
    FOnExecute: TAgentToolExecuteEvent;
  published
    property OnExecute: TAgentToolExecuteEvent read FOnExecute write FOnExecute;
  end;

  { Collection of user-defined tools }
  TAgentTools = class(TCollection)
  private
    FOwner: TPersistent;
    function GetItem(AIndex: integer): TAgentUserTool;
    procedure SetItem(AIndex: integer; const AValue: TAgentUserTool);
  protected
    function GetOwner: TPersistent; override;
  public
    constructor Create(AOwner: TPersistent);
    function Add: TAgentUserTool;
    property Items[AIndex: integer]: TAgentUserTool read GetItem write SetItem; default;
  end;

  { Executes file-related agent tools }
  TAgentToolRuntime = class
  private
    FRootPath: string;
    FToolPathAliases: TStringList;
    FAllowAccessToSystem: boolean;
    FBlockSensitiveFiles: boolean;
    FLoadAgentsMd: boolean;
    FAgentsFileName: string;
    FMaxToolOutputBytes: integer;
    FPreviewLimit: integer;
    FPreview: string;
    FOnLog: TAgentToolLogEvent;
    FWebOptions: TAgentWebOptions;
    FOnExecCommand: TAgentToolExecCommandEvent;
    FOnAskUser: TAgentToolAskUserEvent;
    FOnSuggestInput: TAgentToolSuggestInputEvent;
    FOnCancelled: TAgentToolCancelledEvent;
    FOnPlanTool: TAgentToolPlanEvent;
    FEventSender: TObject;
    FSkills: TAgentSkillsManager;

    function GetEffectiveRootPath: string;
    function NormalizeToolPath(const APath: string): string;
    function ExpandCommandPathAliases(const ACommand, AShell: string): string;
    function SafePath(const ARelPath: string): string;
    function SafePathError: string;
    function BuildFileNotFoundError(const AFullPath, ARelPath: string): string;

    function DoReadFile(AArgs: TJSONObject): string;
    function DoReadFilePreview(AArgs: TJSONObject): string;
    function DoReadFileLines(AArgs: TJSONObject): string;
    function DoReadAgentsMd(AArgs: TJSONObject): string;
    function DoWriteFile(AArgs: TJSONObject): string;
    function DoListFiles(AArgs: TJSONObject): string;
    function DoOpenFile(AArgs: TJSONObject): string;
    function DoEditFile(AArgs: TJSONObject): string;
    function DoInsertCode(AArgs: TJSONObject): string;
    function DoReplaceRange(AArgs: TJSONObject): string;
    function DoApplyPatch(AArgs: TJSONObject): string;
    function DoDeleteFile(AArgs: TJSONObject): string;
    function DoMoveFile(AArgs: TJSONObject): string;
    function DoCopyFile(AArgs: TJSONObject): string;
    function DoFileInfo(AArgs: TJSONObject): string;
    function DoCreateDirectory(AArgs: TJSONObject): string;
    function DoGlob(AArgs: TJSONObject): string;
    function DoGrep(AArgs: TJSONObject): string;
    function DoExecCommand(AArgs: TJSONObject): string;

    function DoGitCommand(const AFullCommand: string): string;
    function DoGitStatus(AArgs: TJSONObject): string;
    function DoGitDiff(AArgs: TJSONObject): string;
    function DoGitLog(AArgs: TJSONObject): string;
    function DoGitCommit(AArgs: TJSONObject): string;

    function DoAskUser(AArgs: TJSONObject): string;
    function DoSuggestInput(AArgs: TJSONObject): string;

    function CheckUrlSafety(const AUrl: string; out AErrorMsg: string): boolean;
    function DoWebFetchInternal(const AUrl: string; out AContent, AErrorMsg: string): boolean;
    function DoWebFetch(AArgs: TJSONObject): string;
    function DoWebSearch(AArgs: TJSONObject): string;

    function DoSkillSearch(AArgs: TJSONObject): string;
    function DoSkillFetch(AArgs: TJSONObject): string;
    function DoLoadSkill(AArgs: TJSONObject): string;

    procedure AddPreviewLine(AKind: char; ALineNumber: integer; const AText: string);
    procedure AddPreviewLimitMarker(AMaxBytes: int64);
    procedure AddPreviewText(const AText: string);
    procedure AddExecCommandPreview(const AText: string);
    procedure AddDiffPreview(const AText: string);
  public
  public
    constructor Create;
    destructor Destroy; override;

    procedure Configure(const ARootPath: string; AToolPathAliases: TStrings;
      AAllowAccessToSystem, ABlockSensitiveFiles, ALoadAgentsMd: boolean; const AAgentsFileName, ASkillsPath: string;
      AMaxToolOutputBytes, APreviewLimit: integer; AOnLog: TAgentToolLogEvent; AOnExecCommand: TAgentToolExecCommandEvent;
      AOnAskUser: TAgentToolAskUserEvent; AOnSuggestInput: TAgentToolSuggestInputEvent;
      AOnCancelled: TAgentToolCancelledEvent; AWebOptions: TAgentWebOptions; ASkillsOptions: TAgentSkillsOptions;
      AEventSender: TObject; AOnPlanTool: TAgentToolPlanEvent);

    function Execute(AKind: TAgentToolKind; AArgs: TJSONObject): string;
    procedure SetErrorPreview(const AToolName, AResult: string);
    property Preview: string read FPreview;
  end;

  { Registry containing the built-in tool definitions }
  TAgentToolRegistry = class
  private
    FTools: TList;
    FToolAliases: TStringList;
    FSkillsOptions: TAgentSkillsOptions;
    procedure AddTool(AToolClass: TAgentToolClass; AKind: TAgentToolKind; AFeature: TAgentFeature;
      const AName, ADescription, AParameters: string);
    procedure AddToolAlias(const AAlias, ATarget: string);
    procedure AddFileTools(const AAgentsFileName: string; AMaxToolOutputBytes: integer);
    procedure AddExecTool;
    procedure AddGitTools;
    procedure AddInteractiveTools;
    procedure AddPlanTools;
    procedure AddFinishTool;
    procedure AddWebTools;
    procedure AddSkillsTools;
    function GetTool(AIndex: integer): TAgentTool;
  public
    constructor Create(AFeatures: TAgentFeatures; const AAgentsFileName: string; AMaxToolOutputBytes: integer = 65536;
      ASkillsOptions: TAgentSkillsOptions = nil);
    destructor Destroy; override;
    function ResolveToolName(const AName: string): string;
    function FindTool(const AName: string): TAgentTool;
    function BuildToolsSchemaJson(AUserTools: TAgentTools): string;
    function BuildToolsNames(AUserTools: TAgentTools): string;
    property Tools[AIndex: integer]: TAgentTool read GetTool;
    function Count: integer;
  end;

  { Executes built-in and user-defined agent tools }
  TAgentToolExecutor = class
  public
    function Execute(AOwner: TObject; AFeatures, AEnabledFeatures: TAgentFeatures; ADisabledTools: TStrings;
      const AAgentsFileName: string; AUserTools: TAgentTools; AToolRuntime: TAgentToolRuntime;
      const AName, AArgsJson: string; AOnUnknown: TAgentToolUnknownEvent): string;
  end;

implementation

{%Region -fold TAgentWebOptions }

constructor TAgentWebOptions.Create;
begin
  inherited Create;
  FSearchUrl := 'https://lite.duckduckgo.com/lite/?q={query}';
  FUserAgent := 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36';
  FRequestTimeout := 15000;
  FMaxResponseBytes := 65536;
  FStripHtml := True;
  FBlockLocalhost := True;
  FBlockPrivateIPs := True;
  FAllowedHosts := TStringList.Create;
  FAllowedHosts.CaseSensitive := False;
  FAllowedHosts.OnChange := @AllowedHostsChanged;
end;

destructor TAgentWebOptions.Destroy;
begin
  FAllowedHosts.Free;
  inherited Destroy;
end;

procedure TAgentWebOptions.Assign(Source: TPersistent);
var
  Src: TAgentWebOptions;
begin
  if Source is TAgentWebOptions then
  begin
    Src := TAgentWebOptions(Source);
    FUpdating := True;
    try
      FSearchUrl := Src.FSearchUrl;
      FUserAgent := Src.FUserAgent;
      FRequestTimeout := Src.FRequestTimeout;
      FMaxResponseBytes := Src.FMaxResponseBytes;
      FStripHtml := Src.FStripHtml;
      FBlockLocalhost := Src.FBlockLocalhost;
      FBlockPrivateIPs := Src.FBlockPrivateIPs;
      FAllowedHosts.Assign(Src.FAllowedHosts);
    finally
      FUpdating := False;
    end;
    Changed;
  end
  else
    inherited Assign(Source);
end;

procedure TAgentWebOptions.Changed;
begin
  if not FUpdating and Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TAgentWebOptions.AllowedHostsChanged(Sender: TObject);
begin
  Changed;
end;

procedure TAgentWebOptions.SetSearchUrl(const AValue: string);
begin
  if FSearchUrl = AValue then
    Exit;

  FSearchUrl := AValue;
  Changed;
end;

procedure TAgentWebOptions.SetUserAgent(const AValue: string);
begin
  if FUserAgent = AValue then
    Exit;

  FUserAgent := AValue;
  Changed;
end;

procedure TAgentWebOptions.SetRequestTimeout(AValue: integer);
begin
  if FRequestTimeout = AValue then
    Exit;

  FRequestTimeout := AValue;
  Changed;
end;

procedure TAgentWebOptions.SetMaxResponseBytes(AValue: integer);
begin
  if FMaxResponseBytes = AValue then
    Exit;

  FMaxResponseBytes := AValue;
  Changed;
end;

procedure TAgentWebOptions.SetStripHtml(AValue: boolean);
begin
  if FStripHtml = AValue then
    Exit;

  FStripHtml := AValue;
  Changed;
end;

procedure TAgentWebOptions.SetBlockLocalhost(AValue: boolean);
begin
  if FBlockLocalhost = AValue then
    Exit;

  FBlockLocalhost := AValue;
  Changed;
end;

procedure TAgentWebOptions.SetBlockPrivateIPs(AValue: boolean);
begin
  if FBlockPrivateIPs = AValue then
    Exit;

  FBlockPrivateIPs := AValue;
  Changed;
end;

procedure TAgentWebOptions.SetAllowedHosts(const AValue: TStringList);
begin
  if AValue = nil then
    Exit;

  FAllowedHosts.Assign(AValue);
end;

{%EndRegion}

{%Region -fold TAgentSkillsOptions }

constructor TAgentSkillsOptions.Create;
begin
  inherited Create;
  FSearchUrl := 'https://skills.sh/api/search?q={query}&limit={limit}';
  FDownloadUrl := 'https://skills.sh/api/download/{owner}/{repository}/{skill}';
  FUserAgent := 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36';
  FRequestTimeout := 15000;
  FMaxResponseBytes := 65536;
  FSearchLimit := 10;
  FDetailedSearch := True;
end;

procedure TAgentSkillsOptions.Assign(Source: TPersistent);
var
  Src: TAgentSkillsOptions;
begin
  if Source is TAgentSkillsOptions then
  begin
    Src := TAgentSkillsOptions(Source);
    FUpdating := True;
    try
      FSearchUrl := Src.FSearchUrl;
      FDownloadUrl := Src.FDownloadUrl;
      FUserAgent := Src.FUserAgent;
      FRequestTimeout := Src.FRequestTimeout;
      FMaxResponseBytes := Src.FMaxResponseBytes;
      FSearchLimit := Src.FSearchLimit;
      FDetailedSearch := Src.FDetailedSearch;
    finally
      FUpdating := False;
    end;
    Changed;
  end
  else
    inherited Assign(Source);
end;

procedure TAgentSkillsOptions.Changed;
begin
  if not FUpdating and Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TAgentSkillsOptions.SetSearchUrl(const AValue: string);
begin
  if FSearchUrl = AValue then
    Exit;

  FSearchUrl := AValue;
  Changed;
end;

procedure TAgentSkillsOptions.SetDownloadUrl(const AValue: string);
begin
  if FDownloadUrl = AValue then
    Exit;

  FDownloadUrl := AValue;
  Changed;
end;

procedure TAgentSkillsOptions.SetUserAgent(const AValue: string);
begin
  if FUserAgent = AValue then
    Exit;

  FUserAgent := AValue;
  Changed;
end;

procedure TAgentSkillsOptions.SetRequestTimeout(AValue: integer);
begin
  if FRequestTimeout = AValue then
    Exit;

  FRequestTimeout := AValue;
  Changed;
end;

procedure TAgentSkillsOptions.SetMaxResponseBytes(AValue: integer);
begin
  if FMaxResponseBytes = AValue then
    Exit;

  FMaxResponseBytes := AValue;
  Changed;
end;

procedure TAgentSkillsOptions.SetSearchLimit(AValue: integer);
begin
  if FSearchLimit = AValue then
    Exit;

  FSearchLimit := AValue;
  Changed;
end;

procedure TAgentSkillsOptions.SetDetailedSearch(AValue: boolean);
begin
  if FDetailedSearch = AValue then
    Exit;

  FDetailedSearch := AValue;
  Changed;
end;

{%EndRegion}

{%Region -fold TAgentToolAskUserCall }

procedure TAgentToolAskUserCall.Invoke;
begin
  Allow := True;
  Answer := string.Empty;
  if Assigned(Handler) then
  try
    Handler(Sender, Question, Answer, Allow);
  except
    Allow := False;
  end;
end;

procedure TAgentToolSuggestInputCall.Invoke;
begin
  if Assigned(Handler) then
  try
    Handler(Sender, Text);
  except
    ; // Ignore host handler errors
  end;
end;

{%EndRegion}

{%Region -fold TAgentTools }

constructor TAgentTools.Create(AOwner: TPersistent);
begin
  inherited Create(TAgentUserTool);
  FOwner := AOwner;
end;

function TAgentTools.GetOwner: TPersistent;
begin
  Result := FOwner;
end;

function TAgentTools.GetItem(AIndex: integer): TAgentUserTool;
begin
  Result := TAgentUserTool(inherited Items[AIndex]);
end;

procedure TAgentTools.SetItem(AIndex: integer; const AValue: TAgentUserTool);
begin
  inherited Items[AIndex] := AValue;
end;

function TAgentTools.Add: TAgentUserTool;
begin
  Result := TAgentUserTool(inherited Add);
end;

{%EndRegion}

{%Region -fold TAgentSkillsManager }

constructor TAgentSkillsManager.Create(const APath: string);
begin
  inherited Create;
  FPath := APath;
  FOptions := TAgentSkillsOptions.Create;
end;

destructor TAgentSkillsManager.Destroy;
begin
  FOptions.Free;
  inherited Destroy;
end;

function TAgentSkillsManager.IsValidSkillName(const AName: string): boolean;
var
  I: integer;
  C: char;
  Name: string;
begin
  Result := False;
  Name := LowerCase(AName);

  if (Name = string.Empty) or (Name = '.') or (Name = '..') then
    Exit;

  for I := 1 to Length(Name) do
  begin
    C := Name[I];
    if not (C in ['a'..'z', '0'..'9', '-', '_']) then
      Exit;
  end;

  Result := True;
end;

function TAgentSkillsManager.IsValidSourceSegment(const AValue: string): boolean;
var
  I: integer;
  C: char;
begin
  Result := False;

  if (AValue = string.Empty) or (AValue = '.') or (AValue = '..') then
    Exit;

  for I := 1 to Length(AValue) do
  begin
    C := AValue[I];
    if not (C in ['a'..'z', 'A'..'Z', '0'..'9', '-', '_', '.']) then
      Exit;
  end;

  Result := True;
end;

function TAgentSkillsManager.SkillDirectory(const AName: string): string;
var
  Name: string;
begin
  Result := string.Empty;

  Name := LowerCase(Trim(AName));

  if (Trim(FPath) = string.Empty) or not IsValidSkillName(Name) then
    Exit;

  Result := IncludeTrailingPathDelimiter(ExpandFileName(FPath)) + Name;
end;

function TAgentSkillsManager.ReadSkillMetadata(const AFileName: string; out AName, ADescription: string): boolean;
var
  Lines: TStringList;
  I, P: integer;
  Line, Key, Value: string;
  InFrontmatter: boolean;
begin
  Result := False;
  AName := string.Empty;
  ADescription := string.Empty;

  if not FileExists(AFileName) then
    Exit;

  Lines := TStringList.Create;
  try
    try
      Lines.LoadFromFile(AFileName);
    except
      Exit;
    end;

    if (Lines.Count = 0) or (Trim(Lines[0]) <> '---') then
      Exit;

    InFrontmatter := True;

    for I := 1 to Lines.Count - 1 do
    begin
      Line := Trim(Lines[I]);

      if Line = '---' then
      begin
        InFrontmatter := False;
        Break;
      end;

      if not InFrontmatter then
        Break;

      P := Pos(':', Line);
      if P <= 1 then
        Continue;

      Key := LowerCase(Trim(Copy(Line, 1, P - 1)));
      Value := Trim(Copy(Line, P + 1, MaxInt));

      if (Length(Value) >= 2) and (((Value[1] = '"') and (Value[Length(Value)] = '"')) or
        ((Value[1] = '''') and (Value[Length(Value)] = ''''))) then
        Value := Copy(Value, 2, Length(Value) - 2);

      if Key = 'name' then
        AName := Value
      else if Key = 'description' then
        ADescription := Value;
    end;

    Result := (AName <> string.Empty) and (ADescription <> string.Empty);
  finally
    Lines.Free;
  end;
end;

function TAgentSkillsManager.ReadSkillDescription(const AID: string): string;
var
  Parts: TStringList;
  Lines: TStringList;
  Content, Url, ErrorMsg: string;
  Key, Value, Line: string;
  Data, FilesData, ItemData, ContentData: TJSONData;
  Files: TJSONArray;
  FileObj: TJSONObject;
  I, J, P: integer;
begin
  Result := string.Empty;
  Parts := TStringList.Create;
  Lines := TStringList.Create;
  Data := nil;
  try
    Parts.Delimiter := '/';
    Parts.StrictDelimiter := True;
    Parts.DelimitedText := AID;

    if (Parts.Count <> 3) or not IsValidSourceSegment(Parts[0]) or not IsValidSourceSegment(Parts[1]) or
      not IsValidSkillName(Parts[2]) then
      Exit;

    Url := FOptions.DownloadUrl;
    Url := StringReplace(Url, '{owner}', Parts[0].UrlEncode, [rfReplaceAll]);
    Url := StringReplace(Url, '{repository}', Parts[1].UrlEncode, [rfReplaceAll]);
    Url := StringReplace(Url, '{skill}', Parts[2].UrlEncode, [rfReplaceAll]);

    if not HttpGet(Url, Content, ErrorMsg) then
      Exit;

    try
      Data := GetJSON(Content);
    except
      Exit;
    end;

    if not (Data is TJSONObject) then
      Exit;

    FilesData := TJSONObject(Data).Find('files');
    if not (FilesData is TJSONArray) then
      Exit;

    Files := TJSONArray(FilesData);

    for I := 0 to Files.Count - 1 do
    begin
      ItemData := Files.Items[I];
      if not (ItemData is TJSONObject) then
        Continue;

      FileObj := TJSONObject(ItemData);
      if not SameText(FileObj.Get('path', string.Empty), 'SKILL.md') then
        Continue;

      ContentData := FileObj.Find('contents');
      if (ContentData = nil) or (ContentData.JSONType <> jtString) then
        Break;

      Lines.Text := ContentData.AsString;

      if (Lines.Count = 0) or (Trim(Lines[0]) <> '---') then
        Break;

      for J := 1 to Lines.Count - 1 do
      begin
        Line := Trim(Lines[J]);

        if Line = '---' then
          Break;

        P := Pos(':', Line);
        if P <= 1 then
          Continue;

        Key := LowerCase(Trim(Copy(Line, 1, P - 1)));
        if Key <> 'description' then
          Continue;

        Value := Trim(Copy(Line, P + 1, MaxInt));

        if (Length(Value) >= 2) and (((Value[1] = '"') and (Value[Length(Value)] = '"')) or
          ((Value[1] = '''') and (Value[Length(Value)] = ''''))) then
          Value := Copy(Value, 2, Length(Value) - 2);

        Result := Value;
        Break;
      end;

      Break;
    end;
  finally
    Data.Free;
    Lines.Free;
    Parts.Free;
  end;
end;

function TAgentSkillsManager.Catalog: string;
var
  SearchRec: TSearchRec;
  Skills: TStringList;
  Name, Description, FileName: string;
  RootPath: string;
begin
  Result := string.Empty;

  if Trim(FPath) = string.Empty then
    Exit;

  RootPath := ExpandFileName(FPath);

  if not DirectoryExists(RootPath) then
    Exit;

  Skills := TStringList.Create;
  try
    Skills.Sorted := True;
    Skills.CaseSensitive := False;

    if FindFirst(IncludeTrailingPathDelimiter(RootPath) + '*', faDirectory, SearchRec) = 0 then
    begin
      try
        repeat
          if (SearchRec.Name = '.') or (SearchRec.Name = '..') then
            Continue;

          FileName := IncludeTrailingPathDelimiter(RootPath) + SearchRec.Name + PathDelim + 'SKILL.md';

          if not ReadSkillMetadata(FileName, Name, Description) then
            Continue;

          Skills.Add('- ' + Name + ': ' + Description);
        until FindNext(SearchRec) <> 0;
      finally
        FindClose(SearchRec);
      end;
    end;

    Result := Skills.Text;
  finally
    Skills.Free;
  end;
end;

function TAgentSkillsManager.ReadResource(const AName, AResource: string; out AContent, AError: string): boolean;
var
  BasePath, FullPath, Resource: string;
  Lines: TStringList;
begin
  Result := False;
  AContent := string.Empty;
  AError := string.Empty;

  BasePath := SkillDirectory(AName);

  if BasePath = string.Empty then
  begin
    AError := 'invalid skill name or SkillsPath is not configured';
    Exit;
  end;

  if AResource = string.Empty then
    Resource := 'SKILL.md'
  else
    Resource := StringReplace(AResource, '/', PathDelim, [rfReplaceAll]);

  if (Resource[1] = PathDelim) or (ExtractFileDrive(Resource) <> string.Empty) then
  begin
    AError := 'absolute resource paths are not allowed';
    Exit;
  end;

  FullPath := ExpandFileName(IncludeTrailingPathDelimiter(BasePath) + Resource);

  if Copy(FullPath, 1, Length(IncludeTrailingPathDelimiter(ExpandFileName(BasePath)))) <>
    IncludeTrailingPathDelimiter(ExpandFileName(BasePath)) then
  begin
    AError := 'resource path is outside the skill directory';
    Exit;
  end;

  if not FileExists(FullPath) then
  begin
    AError := 'skill resource not found: ' + Resource;
    Exit;
  end;

  Lines := TStringList.Create;
  try
    try
      Lines.LoadFromFile(FullPath);
      AContent := Lines.Text;
      Result := True;
    except
      on E: Exception do
        AError := E.Message;
    end;
  finally
    Lines.Free;
  end;
end;

function TAgentSkillsManager.GetSkill(const AName, AResource: string; out AContent, AError: string): boolean;
begin
  Result := ReadResource(AName, AResource, AContent, AError);
end;

function TAgentSkillsManager.CreateSkill(const AName: string; out AError: string): boolean;
var
  Dir, FileName: string;
  Lines: TStringList;
begin
  Result := False;
  AError := string.Empty;

  Dir := SkillDirectory(AName);

  if Dir = string.Empty then
  begin
    AError := 'invalid skill name or SkillsPath is not configured';
    Exit;
  end;

  if DirectoryExists(Dir) then
  begin
    AError := 'skill already exists: ' + AName;
    Exit;
  end;

  if not ForceDirectories(Dir) then
  begin
    AError := 'cannot create skill directory';
    Exit;
  end;

  FileName := IncludeTrailingPathDelimiter(Dir) + 'SKILL.md';

  Lines := TStringList.Create;
  try
    Lines.Text :=
      '---' + LineEnding + 'name: ' + LowerCase(AName) + LineEnding + 'description: Describe what this skill does.' +
      LineEnding + '---' + LineEnding + LineEnding + '# ' + AName + LineEnding + LineEnding +
      'Describe the instructions for this skill.';
    try
      Lines.SaveToFile(FileName);
      Result := True;
    except
      on E: Exception do
        AError := E.Message;
    end;
  finally
    Lines.Free;
  end;
end;

function TAgentSkillsManager.SetSkill(const AName, AContent: string; out AError: string): boolean;
var
  Dir, FileName: string;
  Lines: TStringList;
begin
  Result := False;
  AError := string.Empty;

  Dir := SkillDirectory(AName);

  if Dir = string.Empty then
  begin
    AError := 'invalid skill name or SkillsPath is not configured';
    Exit;
  end;

  if not DirectoryExists(Dir) then
  begin
    AError := 'skill not found: ' + AName;
    Exit;
  end;

  if (Pos('name:', AContent) = 0) or (Pos('description:', AContent) = 0) then
  begin
    AError := 'SKILL.md must contain name and description metadata';
    Exit;
  end;

  FileName := IncludeTrailingPathDelimiter(Dir) + 'SKILL.md';

  Lines := TStringList.Create;
  try
    Lines.Text := AContent;
    try
      Lines.SaveToFile(FileName);
      Result := True;
    except
      on E: Exception do
        AError := E.Message;
    end;
  finally
    Lines.Free;
  end;
end;

function TAgentSkillsManager.RemoveSkill(const AName: string; out AError: string): boolean;
var
  Dir: string;
begin
  Result := False;
  AError := string.Empty;

  Dir := SkillDirectory(AName);

  if Dir = string.Empty then
  begin
    AError := 'invalid skill name or SkillsPath is not configured';
    Exit;
  end;

  if not DirectoryExists(Dir) then
  begin
    AError := 'skill not found: ' + AName;
    Exit;
  end;

  Result := DeleteDirectory(Dir, False);

  if not Result then
    AError := 'cannot remove skill directory';
end;

function TAgentSkillsManager.HttpGet(const AUrl: string; out AContent, AError: string): boolean;
var
  Headers, Cookies, ResponseHeaders: TStringList;
  Err: boolean;
  Timeout: TTimeout;
begin
  Result := False;
  AContent := string.Empty;
  AError := string.Empty;

  Headers := TStringList.Create;
  Cookies := TStringList.Create;
  ResponseHeaders := nil;
  try
    try
      Timeout.Connection := FOptions.RequestTimeout;
      Timeout.Request := FOptions.RequestTimeout;

      AContent := TNetwork.WebRequest(wmGet, AUrl, '', Headers, FOptions.UserAgent, '', 'application/json',
        False, Default(TProxy), Timeout, Cookies, ResponseHeaders, Err);

      if Err then
      begin
        AError := AContent;
        AContent := string.Empty;
        Exit;
      end;

      if Length(AContent) > FOptions.MaxResponseBytes then
      begin
        AError := 'Skills response exceeds the configured size limit';
        AContent := string.Empty;
        Exit;
      end;

      Result := True;
    except
      on E: Exception do
        AError := E.Message;
    end;
  finally
    Headers.Free;
    Cookies.Free;
    ResponseHeaders.Free;
  end;
end;

function TAgentSkillsManager.Search(const AQuery: string; out AError: string): string;
var
  Content, Url: string;
  Data: TJSONData;
  Skills: TJSONArray;
  Item: TJSONObject;
  I: integer;
  ID, Description: string;
begin
  Result := string.Empty;
  AError := string.Empty;

  if Length(Trim(AQuery)) < 2 then
  begin
    AError := 'search query must contain at least two characters';
    Exit;
  end;

  Url := FOptions.SearchUrl;
  Url := StringReplace(Url, '{query}', Trim(AQuery).UrlEncode, [rfReplaceAll]);
  Url := StringReplace(Url, '{limit}', IntToStr(FOptions.SearchLimit), [rfReplaceAll]);

  if (Url = string.Empty) or (Pos('{query}', FOptions.SearchUrl) = 0) then
  begin
    AError := 'invalid skill search URL template: {query} is required';
    Exit;
  end;

  if not HttpGet(Url, Content, AError) then
    Exit;

  Data := nil;
  try
    try
      Data := GetJSON(Content);

      if not (Data is TJSONObject) then
      begin
        AError := 'invalid skills.sh search response';
        Exit;
      end;

      if not (TJSONObject(Data).Find('skills') is TJSONArray) then
      begin
        AError := 'skills.sh search response has no skills array';
        Exit;
      end;

      Skills := TJSONArray(TJSONObject(Data).Find('skills'));

      if FOptions.DetailedSearch then
      begin
        for I := 0 to Skills.Count - 1 do
        begin
          if not (Skills.Items[I] is TJSONObject) then
            Continue;

          Item := TJSONObject(Skills.Items[I]);
          ID := Item.Get('id', string.Empty);

          if ID = string.Empty then
            Continue;

          // Description lookup must not interrupt the search
          try
            Description := ReadSkillDescription(ID);
          except
            Description := string.Empty;
          end;

          if (Description <> string.Empty) and (Item.Find('description') = nil) then
            Item.Add('description', Description);
        end;
      end;

      Result := Data.AsJSON;
    except
      on E: Exception do
        AError := 'cannot parse skills.sh response: ' + E.Message;
    end;
  finally
    Data.Free;
  end;
end;

function TAgentSkillsManager.Fetch(const AID: string; out AError: string): string;
const
  MAX_FILES = 100;
  MAX_TOTAL_BYTES = 4 * 1024 * 1024;
var
  Parts: TStringList;
  Content, Url, TargetName, TargetDir, RootPrefix: string;
  RelPath, FullPath, FileContent: string;
  Data, FilesData, ItemData, ContentData: TJSONData;
  FileObj: TJSONObject;
  Files: TJSONArray;
  Stream: TFileStream;
  I: integer;
  TotalBytes: int64;
  HasSkillFile: boolean;
  SkillName, SkillDescription: string;
begin
  Result := string.Empty;
  AError := string.Empty;
  Data := nil;
  Parts := TStringList.Create;
  try
    Parts.Delimiter := '/';
    Parts.StrictDelimiter := True;
    Parts.DelimitedText := AID;

    if (Parts.Count <> 3) or not IsValidSourceSegment(Parts[0]) or not IsValidSourceSegment(Parts[1]) or
      not IsValidSkillName(Parts[2]) then
    begin
      AError := 'skill ID must have the format owner/repository/skill';
      Exit;
    end;

    TargetName := LowerCase(Parts[2]);
    TargetDir := SkillDirectory(TargetName);

    if TargetDir = string.Empty then
    begin
      AError := 'SkillsPath is not configured';
      Exit;
    end;

    if DirectoryExists(TargetDir) then
    begin
      AError := 'skill already installed: ' + TargetName;
      Exit;
    end;

    Url := FOptions.DownloadUrl;
    Url := StringReplace(Url, '{owner}', Parts[0].UrlEncode, [rfReplaceAll]);
    Url := StringReplace(Url, '{repository}', Parts[1].UrlEncode, [rfReplaceAll]);
    Url := StringReplace(Url, '{skill}', Parts[2].UrlEncode, [rfReplaceAll]);

    if (Url = string.Empty) or (Pos('{owner}', FOptions.DownloadUrl) = 0) or (Pos('{repository}', FOptions.DownloadUrl) = 0) or
      (Pos('{skill}', FOptions.DownloadUrl) = 0) then
    begin
      AError := 'invalid skill download URL template';
      Exit;
    end;

    if not HttpGet(Url, Content, AError) then
      Exit;

    try
      Data := GetJSON(Content);
    except
      AError := 'invalid skills.sh download response';
      Exit;
    end;

    if not (Data is TJSONObject) then
    begin
      AError := 'invalid skills.sh download response';
      Exit;
    end;

    FilesData := TJSONObject(Data).Find('files');

    if not (FilesData is TJSONArray) then
    begin
      AError := 'skill files are not available on skills.sh';
      Exit;
    end;

    Files := TJSONArray(FilesData);

    if (Files.Count = 0) or (Files.Count > MAX_FILES) then
    begin
      AError := 'skill file count is outside the allowed limits';
      Exit;
    end;

    if not ForceDirectories(TargetDir) then
    begin
      AError := 'cannot create skill directory';
      Exit;
    end;

    RootPrefix := IncludeTrailingPathDelimiter(ExpandFileName(TargetDir));
    TotalBytes := 0;
    HasSkillFile := False;

    try
      for I := 0 to Files.Count - 1 do
      begin
        ItemData := Files.Items[I];

        if not (ItemData is TJSONObject) then
          raise Exception.Create('invalid skill file entry');

        FileObj := TJSONObject(ItemData);
        RelPath := FileObj.Get('path', string.Empty);
        ContentData := FileObj.Find('contents');

        if (RelPath = string.Empty) or (ContentData = nil) or (ContentData.JSONType <> jtString) then
          raise Exception.Create('invalid skill file data');

        RelPath := StringReplace(RelPath, '/', PathDelim, [rfReplaceAll]);

        if (RelPath[1] = PathDelim) or (ExtractFileDrive(RelPath) <> string.Empty) then
          raise Exception.Create('absolute skill file paths are not allowed');

        if Pos('..', RelPath) > 0 then
          raise Exception.Create('parent directory references are not allowed');

        FullPath := ExpandFileName(RootPrefix + RelPath);

        if Copy(FullPath, 1, Length(RootPrefix)) <> RootPrefix then
          raise Exception.Create('skill file is outside the installation directory');

        FileContent := ContentData.AsString;
        Inc(TotalBytes, Length(FileContent));

        if TotalBytes > MAX_TOTAL_BYTES then
          raise Exception.Create('skill exceeds the maximum installation size');

        if SameText(RelPath, 'SKILL.md') then
          HasSkillFile := True;

        ForceDirectories(ExtractFileDir(FullPath));

        Stream := TFileStream.Create(FullPath, fmCreate);
        try
          if FileContent <> string.Empty then
            Stream.WriteBuffer(FileContent[1], Length(FileContent));
        finally
          Stream.Free;
        end;
      end;

      if not HasSkillFile then
        raise Exception.Create('downloaded skill does not contain SKILL.md');

      // Validate the downloaded skill metadata
      if not ReadSkillMetadata(IncludeTrailingPathDelimiter(TargetDir) + 'SKILL.md', SkillName, SkillDescription) then
        raise Exception.Create('SKILL.md has invalid name or description metadata');

      Result := '{"ok":true,"id":' + AID.ToJSON + ',"name":' + TargetName.ToJSON + ',"path":' + TargetDir.ToJSON + '}';
    except
      on E: Exception do
      begin
        DeleteDirectory(TargetDir, False);
        AError := E.Message;
      end;
    end;
  finally
    Data.Free;
    Parts.Free;
  end;
end;

{%EndRegion}

{%Region -fold TAgentToolRuntime }

constructor TAgentToolRuntime.Create;
begin
  inherited Create;
  FToolPathAliases := TStringList.Create;
  FToolPathAliases.CaseSensitive := False;
  FWebOptions := TAgentWebOptions.Create;
  FSkills := TAgentSkillsManager.Create;
end;

destructor TAgentToolRuntime.Destroy;
begin
  FSkills.Free;
  FWebOptions.Free;
  FToolPathAliases.Free;
  inherited Destroy;
end;

procedure TAgentToolRuntime.Configure(const ARootPath: string; AToolPathAliases: TStrings;
  AAllowAccessToSystem, ABlockSensitiveFiles, ALoadAgentsMd: boolean; const AAgentsFileName, ASkillsPath: string;
  AMaxToolOutputBytes, APreviewLimit: integer; AOnLog: TAgentToolLogEvent; AOnExecCommand: TAgentToolExecCommandEvent;
  AOnAskUser: TAgentToolAskUserEvent; AOnSuggestInput: TAgentToolSuggestInputEvent; AOnCancelled: TAgentToolCancelledEvent;
  AWebOptions: TAgentWebOptions; ASkillsOptions: TAgentSkillsOptions; AEventSender: TObject; AOnPlanTool: TAgentToolPlanEvent);
begin
  FRootPath := ARootPath;
  FOnLog := AOnLog;
  FOnExecCommand := AOnExecCommand;
  FOnAskUser := AOnAskUser;
  FOnSuggestInput := AOnSuggestInput;
  FOnCancelled := AOnCancelled;
  FEventSender := AEventSender;
  FOnPlanTool := AOnPlanTool;
  FSkills.Path := ASkillsPath;

  if AWebOptions <> nil then
    FWebOptions.Assign(AWebOptions);

  if ASkillsOptions <> nil then
    FSkills.Options.Assign(ASkillsOptions);

  if AToolPathAliases <> nil then
    FToolPathAliases.Assign(AToolPathAliases)
  else
    FToolPathAliases.Clear;

  FAllowAccessToSystem := AAllowAccessToSystem;
  FBlockSensitiveFiles := ABlockSensitiveFiles;
  FLoadAgentsMd := ALoadAgentsMd;
  FAgentsFileName := AAgentsFileName;
  FMaxToolOutputBytes := AMaxToolOutputBytes;
  if FMaxToolOutputBytes <= 0 then
    FMaxToolOutputBytes := 65536;
  FPreviewLimit := APreviewLimit;
end;

function TAgentToolRuntime.GetEffectiveRootPath: string;
begin
  Result := FRootPath;
end;

function TAgentToolRuntime.NormalizeToolPath(const APath: string): string;
var
  InputPath, AliasPath, TargetPath, Suffix, BasePath: string;
  I, P, BestLength: integer;
begin
  Result := APath;
  InputPath := StringReplace(Trim(APath), '/', PathDelim, [rfReplaceAll]);
  BestLength := 0;
  TargetPath := string.Empty;

  // Find the longest matching virtual path alias
  for I := 0 to FToolPathAliases.Count - 1 do
  begin
    P := Pos('=', FToolPathAliases[I]);
    if P <= 1 then
      Continue;

    AliasPath := StringReplace(Trim(Copy(FToolPathAliases[I], 1, P - 1)), '/', PathDelim, [rfReplaceAll]);
    AliasPath := ExcludeTrailingPathDelimiter(AliasPath);

    if AliasPath = string.Empty then
      Continue;

    if (Length(AliasPath) > BestLength) and SameText(Copy(InputPath, 1, Length(AliasPath)), AliasPath) and
      ((Length(InputPath) = Length(AliasPath)) or (InputPath[Length(AliasPath) + 1] = PathDelim)) then
    begin
      BestLength := Length(AliasPath);
      TargetPath := Trim(Copy(FToolPathAliases[I], P + 1, MaxInt));
    end;
  end;

  if BestLength = 0 then
  begin
    {$IFDEF WINDOWS}
    // Treat unmapped POSIX absolute paths as workspace-relative paths
    if (Length(APath) > 0) and (APath[1] = '/') then
    begin
      Result := Copy(InputPath, 2, MaxInt);
      while (Length(Result) > 0) and (Result[1] = PathDelim) do
        Delete(Result, 1, 1);
    end;
    {$ENDIF}
    Exit;
  end;

  // Resolve the alias target relative to RootPath
  TargetPath := StringReplace(TargetPath, '/', PathDelim, [rfReplaceAll]);
  if TargetPath = string.Empty then
    TargetPath := '.';

  if TargetPath.IsPathAbsolute then
    BasePath := ExpandFileName(TargetPath)
  else
    BasePath := ExpandFileName(IncludeTrailingPathDelimiter(GetEffectiveRootPath) + TargetPath);

  // Append the remaining path after the matched alias
  Suffix := Copy(InputPath, BestLength + 1, MaxInt);
  while (Length(Suffix) > 0) and (Suffix[1] = PathDelim) do
    Delete(Suffix, 1, 1);

  if Suffix <> string.Empty then
    Result := IncludeTrailingPathDelimiter(BasePath) + Suffix
  else
    Result := BasePath;
end;

function TAgentToolRuntime.ExpandCommandPathAliases(const ACommand, AShell: string): string;
var
  I, TokenStart, TokenEnd: integer;
  QuoteChar: char;
  Token, Normalized, InputPath: string;
  IsPowerShell: boolean;

  function IsAliasedPath(const APath: string): boolean;
  var
    K, P, AliasLength: integer;
    Candidate: string;
  begin
    Result := False;
    InputPath := StringReplace(APath, '/', PathDelim, [rfReplaceAll]);

    // Check configured aliases and respect path segment boundaries
    for K := 0 to FToolPathAliases.Count - 1 do
    begin
      P := Pos('=', FToolPathAliases[K]);
      if P <= 1 then
        Continue;

      Candidate := StringReplace(Trim(Copy(FToolPathAliases[K], 1, P - 1)), '/', PathDelim, [rfReplaceAll]);
      Candidate := ExcludeTrailingPathDelimiter(Candidate);

      AliasLength := Length(Candidate);

      if (AliasLength = 0) or (Length(InputPath) < AliasLength) then
        Continue;

      if not SameText(Copy(InputPath, 1, AliasLength), Candidate) then
        Continue;

      if (Length(InputPath) = AliasLength) or (InputPath[AliasLength + 1] = PathDelim) then
        Exit(True);
    end;
  end;

  function IsCommandBoundary(AIndex: integer): boolean;
  begin
    Result := AIndex = 1;

    if Result then
      Exit;

    Result := (ACommand[AIndex - 1] <= ' ') or (ACommand[AIndex - 1] in ['|', '&', ';', '<', '>', '(']);
  end;

begin
  Result := string.Empty;
  I := 1;
  IsPowerShell := SameText(AShell, 'powershell') or SameText(AShell, 'pwsh');

  while I <= Length(ACommand) do
  begin
    // Only inspect tokens beginning at command argument boundaries
    if not IsCommandBoundary(I) then
    begin
      Result := Result + ACommand[I];
      Inc(I);
      Continue;
    end;

    QuoteChar := #0;
    TokenStart := I;

    // Recognize quoted path arguments
    if (ACommand[I] = '"') or (IsPowerShell and (ACommand[I] = '''')) then
    begin
      QuoteChar := ACommand[I];
      TokenStart := I + 1;
      TokenEnd := TokenStart;

      while (TokenEnd <= Length(ACommand)) and (ACommand[TokenEnd] <> QuoteChar) do
        Inc(TokenEnd);

      if TokenEnd > Length(ACommand) then
      begin
        Result := Result + ACommand[I];
        Inc(I);
        Continue;
      end;
    end
    else
    begin
      // Read an unquoted command argument
      TokenEnd := I;

      while (TokenEnd <= Length(ACommand)) and (ACommand[TokenEnd] > ' ') and not (ACommand[TokenEnd] in
          ['|', '&', ';', '<', '>', '(', ')', '"']) do
        Inc(TokenEnd);

      if TokenEnd = I then
      begin
        Result := Result + ACommand[I];
        Inc(I);
        Continue;
      end;
    end;

    Token := Copy(ACommand, TokenStart, TokenEnd - TokenStart);

    if IsAliasedPath(Token) then
    begin
      Normalized := NormalizeToolPath(Token);

      if QuoteChar <> #0 then
      begin
        Result := Result + QuoteChar + Normalized + QuoteChar;
        I := TokenEnd + 1;
      end
      else
      begin
        // Quote expanded paths when the real directory contains spaces
        if Pos(' ', Normalized) > 0 then
          Result := Result + '"' + Normalized + '"'
        else
          Result := Result + Normalized;

        I := TokenEnd;
      end;
    end
    else
    begin
      Result := Result + ACommand[I];
      Inc(I);
    end;
  end;
end;

function TAgentToolRuntime.SafePath(const ARelPath: string): string;
var
  Root, Full, Normalized: string;

  function ResolveLinks(const APath: string): string;
  var
    WorkPath, PathRoot, Remaining, CurrentPath: string;
    Candidate, Part, LinkTargetPath, Suffix: string;
    LinkTarget: rawbytestring;
    PartEnd, Pass: integer;
    FoundLink: boolean;
  begin
    Result := string.Empty;
    WorkPath := ExpandFileName(APath);
    LinkTarget := '';

    // Resolve links one at a time and restart to detect nested links
    for Pass := 1 to 64 do
    begin
      PathRoot := ExtractFileDrive(WorkPath);

      if PathRoot = string.Empty then
        PathRoot := PathDelim
      else
        PathRoot := IncludeTrailingPathDelimiter(PathRoot);

      Remaining := Copy(WorkPath, Length(PathRoot) + 1, MaxInt);
      CurrentPath := PathRoot;
      FoundLink := False;

      while Remaining <> string.Empty do
      begin
        PartEnd := Pos(PathDelim, Remaining);

        if PartEnd > 0 then
        begin
          Part := Copy(Remaining, 1, PartEnd - 1);
          Delete(Remaining, 1, PartEnd);
        end
        else
        begin
          Part := Remaining;
          Remaining := string.Empty;
        end;

        if Part = string.Empty then
          Continue;

        Candidate := IncludeTrailingPathDelimiter(CurrentPath) + Part;

        // Resolve symbolic links and Windows junctions
        if FileIsSymlink(Candidate) then
        begin
          if not FileGetSymLinkTarget(Candidate, LinkTarget) then
            Exit;

          if LinkTarget.IsPathAbsolute then
            LinkTargetPath := ExpandFileName(LinkTarget)
          else
            LinkTargetPath := ExpandFileName(ExtractFilePath(Candidate) + LinkTarget);

          Suffix := Remaining;

          if Suffix <> string.Empty then
            WorkPath := ExpandFileName(IncludeTrailingPathDelimiter(LinkTargetPath) + Suffix)
          else
            WorkPath := LinkTargetPath;

          FoundLink := True;
          Break;
        end;

        CurrentPath := Candidate;
      end;

      if not FoundLink then
      begin
        Result := WorkPath;
        Exit;
      end;
    end;

    // Reject paths with excessive or circular link chains
    Result := string.Empty;
  end;

begin
  Result := string.Empty;
  Root := IncludeTrailingPathDelimiter(GetEffectiveRootPath);

  // Normalize virtual paths and forward slashes
  Normalized := StringReplace(NormalizeToolPath(ARelPath), '/', PathDelim, [rfReplaceAll]);

  // Collapse duplicate separators for local paths, preserve UNC prefix
  if (Length(Normalized) >= 2) and ((Normalized[1] <> PathDelim) or (Normalized[2] <> PathDelim)) then
    while Pos(PathDelim + PathDelim, Normalized) > 0 do
      Normalized := StringReplace(Normalized, PathDelim + PathDelim, PathDelim, [rfReplaceAll]);

  if Normalized = string.Empty then
    Normalized := '.';

  // Absolute paths are resolved as-is, not prefixed with Root
  if Normalized.IsPathAbsolute then
    Full := ExpandFileName(Normalized)
  else
    Full := ExpandFileName(Root + Normalized);

  // Resolve symbolic links before checking access restrictions
  Root := ResolveLinks(Root);
  Full := ResolveLinks(Full);

  if (Root = string.Empty) or (Full = string.Empty) then
    Exit;

  Root := IncludeTrailingPathDelimiter(Root);

  // Verify the physical path stays inside the workspace when system access is restricted
  if not FAllowAccessToSystem then
  begin
    {$IFDEF WINDOWS}
    if Pos(LowerCase(Root), LowerCase(IncludeTrailingPathDelimiter(Full))) <> 1 then
      Exit;
    {$ELSE}
    if Pos(Root, IncludeTrailingPathDelimiter(Full)) <> 1 then
      Exit;
    {$ENDIF}
  end;

  // Sensitive file protection applies only to files
  if FBlockSensitiveFiles and not DirectoryExists(Full) and IsSensitiveFile(Full) then
    Exit;

  Result := Full;
end;

function TAgentToolRuntime.SafePathError: string;
begin
  if FAllowAccessToSystem then
    Result := '{"error": "path is blocked, it matches a sensitive file pattern"}'
  else
    Result := '{"error": "path outside workspace or blocked, workspace is ' + GetEffectiveRootPath + ', use relative paths"}';
end;

function TAgentToolRuntime.BuildFileNotFoundError(const AFullPath, ARelPath: string): string;
const
  MAX_SUGGESTIONS = 3;
  MAX_DISTANCE = 3;
var
  Dir, BaseName: string;
  Info: TSearchRec;
  Res, Dist, I, J: integer;
  Candidates: TStringList;
  Dists: array of integer = nil;
  TmpName: string;
  TmpDist: integer;
  ErrorObj: TJSONObject;
  Suggestions: TJSONArray;
begin
  Dir := ExtractFileDir(AFullPath);
  BaseName := ExtractFileName(AFullPath);
  Candidates := TStringList.Create;
  try
    if DirectoryExists(Dir) then
    begin
      Res := FindFirst(IncludeTrailingPathDelimiter(Dir) + '*', faAnyFile, Info);
      if Res = 0 then
      try
        repeat
          if (Info.Name <> '.') and (Info.Name <> '..') and ((Info.Attr and faDirectory) = 0) then
          begin
            Dist := LevenshteinDistance(LowerCase(BaseName), LowerCase(Info.Name));
            if (Dist > 0) and (Dist <= MAX_DISTANCE) then
            begin
              Candidates.Add(Info.Name);
              SetLength(Dists, Candidates.Count);
              Dists[Candidates.Count - 1] := Dist;
            end;
          end;
        until FindNext(Info) <> 0;
      finally
        FindClose(Info);
      end;
    end;

    // Bubble sort by distance, list is tiny
    for I := 0 to Candidates.Count - 2 do
      for J := 0 to Candidates.Count - 2 - I do
        if Dists[J] > Dists[J + 1] then
        begin
          TmpName := Candidates[J];
          Candidates[J] := Candidates[J + 1];
          Candidates[J + 1] := TmpName;
          TmpDist := Dists[J];
          Dists[J] := Dists[J + 1];
          Dists[J + 1] := TmpDist;
        end;

    ErrorObj := TJSONObject.Create;
    try
      ErrorObj.Add('error', 'file not found: ' + ARelPath);

      if Candidates.Count > 0 then
      begin
        Suggestions := TJSONArray.Create;
        for I := 0 to Min(Candidates.Count, MAX_SUGGESTIONS) - 1 do
          Suggestions.Add(Candidates[I]);

        ErrorObj.Add('did_you_mean', Suggestions);
      end;

      Result := ErrorObj.AsJSON;
    finally
      ErrorObj.Free;
    end;
  finally
    Candidates.Free;
  end;
end;

function TAgentToolRuntime.Execute(AKind: TAgentToolKind; AArgs: TJSONObject): string;
begin
  FPreview := string.Empty;

  // Block system commands and Git tools when system access is disabled
  if not FAllowAccessToSystem then
    case AKind of
      atkExecCommand:
      begin
        Result := '{"error": "exec_command is disabled when system access is blocked"}';
        Exit;
      end;
      atkGitStatus, atkGitDiff, atkGitLog, atkGitCommit:
      begin
        Result := '{"error": "git tools are disabled when system access is blocked"}';
        Exit;
      end;
      else
        ;
    end;

  case AKind of
    atkListFiles: Result := DoListFiles(AArgs);
    atkGlob: Result := DoGlob(AArgs);
    atkGrep: Result := DoGrep(AArgs);
    atkReadAgentsMd: Result := DoReadAgentsMd(AArgs);
    atkOpenFile: Result := DoOpenFile(AArgs);
    atkFileInfo: Result := DoFileInfo(AArgs);
    atkApplyPatch: Result := DoApplyPatch(AArgs);
    atkWriteFile: Result := DoWriteFile(AArgs);
    atkEditFile: Result := DoEditFile(AArgs);
    atkInsertCode: Result := DoInsertCode(AArgs);
    atkReplaceRange: Result := DoReplaceRange(AArgs);
    atkDeleteFile: Result := DoDeleteFile(AArgs);
    atkMoveFile: Result := DoMoveFile(AArgs);
    atkCopyFile: Result := DoCopyFile(AArgs);
    atkCreateDirectory: Result := DoCreateDirectory(AArgs);
    atkExecCommand: Result := DoExecCommand(AArgs);
    atkGitStatus: Result := DoGitStatus(AArgs);
    atkGitDiff: Result := DoGitDiff(AArgs);
    atkGitLog: Result := DoGitLog(AArgs);
    atkGitCommit: Result := DoGitCommit(AArgs);
    atkAskUser: Result := DoAskUser(AArgs);
    atkSuggestInput: Result := DoSuggestInput(AArgs);
    atkWebFetch: Result := DoWebFetch(AArgs);
    atkWebSearch: Result := DoWebSearch(AArgs);
    atkSkillSearch: Result := DoSkillSearch(AArgs);
    atkSkillFetch: Result := DoSkillFetch(AArgs);
    atkLoadSkill: Result := DoLoadSkill(AArgs);
    atkSubmitPlan, atkUpdatePlan, atkCompleteStep:
      if Assigned(FOnPlanTool) then
        Result := FOnPlanTool(AKind, AArgs)
      else
        Result := '{"error": "plan handler is not assigned"}';
    else
      Result := '{"error": "unsupported file tool"}';
  end;
end;

function TAgentToolRuntime.DoReadFile(AArgs: TJSONObject): string;
const
  // Hard cap to protect memory on accidental huge files
  HARD_LIMIT_BYTES = 16 * 1024 * 1024;
var
  RelPath, FullPath: string;
  Content, Suffix: string;
  ReadCount, FullSize: int64;
  MaxBytes: int64;
  TotalLines, I, LinesShown: integer;
  AllowBinary: boolean;
  Lines: TStringList;
begin
  Result := '{"error": "invalid arguments"}';
  Content := '';
  if AArgs = nil then
    Exit;
  RelPath := AArgs.Get('path', '');
  // Model may emit {"": "path"} or {"filename": "path"} when confused
  if (RelPath = '') and (AArgs.Count = 1) and (AArgs.Names[0] = '') then
    RelPath := AArgs.Items[0].AsString;
  FullPath := SafePath(RelPath);
  if FullPath = '' then
  begin
    Result := SafePathError;
    Exit;
  end;
  if DirectoryExists(FullPath) then
  begin
    Result := '{"error": "path is a directory, use list_files to see its contents"}';
    Exit;
  end;
  if not FileExists(FullPath) then
  begin
    Result := BuildFileNotFoundError(FullPath, RelPath);
    Exit;
  end;
  AllowBinary := GetBoolArg(AArgs, 'allow_binary', False);
  if not AllowBinary and TOS.IsBinaryFile(FullPath) then
  begin
    Result := '{"error": "binary file detected, set allow_binary=true to read it as text"}';
    Exit;
  end;

  // Apply the configured limit and retain the hard memory safety cap
  MaxBytes := FMaxToolOutputBytes;
  if MaxBytes <= 0 then
    MaxBytes := 65536;

  MaxBytes := GetIntArg(AArgs, 'max_bytes', MaxBytes);
  if (MaxBytes <= 0) or (MaxBytes > FMaxToolOutputBytes) then
    MaxBytes := FMaxToolOutputBytes;

  if MaxBytes > HARD_LIMIT_BYTES then
    MaxBytes := HARD_LIMIT_BYTES;

  // Unified read, byte-capped before decoding
  if not ReadTextFileSafe(FullPath, Content, feAuto, 0, -1, MaxBytes, TotalLines, ReadCount, FullSize) then
  begin
    Result := '{"error": "cannot read file"}';
    Exit;
  end;

  // Build the preview from the content already read
  Lines := TStringList.Create;
  try
    Lines.Text := Content;
    for I := 0 to Lines.Count - 1 do
      AddPreviewLine('=', I + 1, Lines[I]);
  finally
    Lines.Free;
  end;

  // Tell the model how much was shown and where to continue
  if FullSize > ReadCount then
  begin
    // Add the limit marker to the terminal preview
    AddPreviewLimitMarker(MaxBytes);

    LinesShown := 0;
    for I := 1 to Length(Content) do
      if Content[I] = #10 then
        Inc(LinesShown);
    Suffix := #10#10 + '[file truncated: showed ' + IntToStr(ReadCount) + ' of ' + IntToStr(FullSize) +
      ' bytes (' + IntToStr(LinesShown) + ' lines, applied max_bytes=' + IntToStr(MaxBytes) + '). ' +
      'Use open_file with start_line=' + IntToStr(LinesShown + 1) +
      ' and line_count=5000 to continue reading from where this message left off, ' +
      'or call open_file again with a larger max_bytes value if the file is small]';
    Content := Content + Suffix;
  end;
  Result := Content.ToJSON;
end;

function TAgentToolRuntime.DoReadFilePreview(AArgs: TJSONObject): string;
const
  DEFAULT_HEAD = 30;
  DEFAULT_TAIL = 30;
  MAX_LINES_PER_EDGE = 500;
  MAX_FILE_SIZE_FOR_PREVIEW = 10 * 1024 * 1024;
var
  RelPath, FullPath: string;
  Lines: TStringList;
  TotalLines, HeadCount, TailCount, I, SkippedCount: integer;
  Size, BytesRead: int64;
  Buf: TStringBuilder;
  Stream: TFileStream;
  Content, PreviewText: string;
  CutLength: integer;
  Truncated: boolean;
begin
  Result := '{"error": "invalid arguments"}';
  if AArgs = nil then
    Exit;
  RelPath := AArgs.Get('path', '');
  // Model may emit {"": "path"} or {"filename": "path"} when confused
  if (RelPath = '') and (AArgs.Count = 1) and (AArgs.Names[0] = '') then
    RelPath := AArgs.Items[0].AsString;
  FullPath := SafePath(RelPath);
  if FullPath = '' then
  begin
    Result := SafePathError;
    Exit;
  end;
  if DirectoryExists(FullPath) then
  begin
    Result := '{"error": "path is a directory, use list_files to see its contents"}';
    Exit;
  end;
  if not FileExists(FullPath) then
  begin
    Result := BuildFileNotFoundError(FullPath, RelPath);
    Exit;
  end;
  Stream := TFileStream.Create(FullPath, fmOpenRead or fmShareDenyNone);
  try
    Size := Stream.Size;
  finally
    Stream.Free;
  end;
  // Preview is meant for quick inspection, refuse absurdly large files
  if Size > MAX_FILE_SIZE_FOR_PREVIEW then
  begin
    Result := '{"error": "file too large for preview (' + IntToStr(Size) +
      ' bytes), use open_file with start_line and end_line to read a specific range"}';
    Exit;
  end;
  if TOS.IsBinaryFile(FullPath) then
  begin
    Result := '{"error": "binary file detected, use open_file with allow_binary=true if needed"}';
    Exit;
  end;
  HeadCount := integer(GetIntArg(AArgs, 'head', DEFAULT_HEAD));
  TailCount := integer(GetIntArg(AArgs, 'tail', DEFAULT_TAIL));
  if HeadCount < 1 then
    HeadCount := DEFAULT_HEAD;
  if HeadCount > MAX_LINES_PER_EDGE then
    HeadCount := MAX_LINES_PER_EDGE;
  if TailCount < 0 then
    TailCount := DEFAULT_TAIL;
  if TailCount > MAX_LINES_PER_EDGE then
    TailCount := MAX_LINES_PER_EDGE;
  // Unified read, encoding auto-detected
  if not ReadTextFileSafe(FullPath, Content, feAuto, 0, -1, 0, TotalLines, BytesRead, Size) then
  begin
    Result := '{"error": "cannot read file"}';
    Exit;
  end;
  Lines := TStringList.Create;
  try
    Lines.Text := Content;
    Buf := TStringBuilder.Create;
    try
      Buf.Append('=== File preview: ' + RelPath + ' ===' + #10);
      Buf.Append(Format('Size: %d bytes, %d lines', [Size, TotalLines]) + #10 + #10);
      if TotalLines <= HeadCount + TailCount then
      begin
        Buf.Append('--- Full content (file is small) ---' + #10);
        for I := 0 to TotalLines - 1 do
        begin
          Buf.Append(Lines[I]);
          Buf.Append(#10);
          AddPreviewLine('=', I + 1, Lines[I]);
        end;
      end
      else
      begin
        Buf.Append(Format('--- First %d lines ---', [HeadCount]) + #10);
        for I := 0 to HeadCount - 1 do
        begin
          Buf.Append(Lines[I]);
          Buf.Append(#10);
          AddPreviewLine('=', I + 1, Lines[I]);
        end;
        SkippedCount := TotalLines - HeadCount - TailCount;
        Buf.Append(#10);
        Buf.Append(Format('[... %d lines skipped, from line %d to line %d ...]', [SkippedCount, HeadCount +
          1, TotalLines - TailCount]) + #10);
        Buf.Append(#10);
        if TailCount > 0 then
        begin
          Buf.Append(Format('--- Last %d lines ---', [TailCount]) + #10);
          for I := TotalLines - TailCount to TotalLines - 1 do
          begin
            Buf.Append(Lines[I]);
            Buf.Append(#10);
            AddPreviewLine('=', I + 1, Lines[I]);
          end;
        end;
      end;
      Buf.Append(#10);
      if Size <= FMaxToolOutputBytes then
        Buf.Append('This file is ' + IntToStr(Size) + ' bytes, it FITS ENTIRELY in a single ' +
          'open_file call. Use open_file(path) now to load the whole file at once.')
      else
      begin
        Buf.Append('This file is ' + IntToStr(Size) + ' bytes, larger than the configured tool output limit. ');
        Buf.Append('Use open_file with max_bytes for the first part, then use start_line with end_line or line_count to read more.');
      end;
      PreviewText := Buf.ToString;

      // Enforce the configured limit on the complete preview
      Truncated := Length(UTF8Encode(PreviewText)) > FMaxToolOutputBytes;

      if Truncated then
      begin
        CutLength := FMaxToolOutputBytes;

        // Avoid cutting a UTF-8 character in the middle
        while (CutLength > 0) and ((Ord(PreviewText[CutLength + 1]) and $C0) = $80) do
          Dec(CutLength);

        PreviewText := Copy(PreviewText, 1, CutLength);
        AddPreviewLimitMarker(FMaxToolOutputBytes);
        PreviewText := PreviewText + LineEnding + '[preview truncated at ' + IntToStr(FMaxToolOutputBytes) + ' bytes]';
      end;

      Result := PreviewText.ToJSON;
    finally
      Buf.Free;
    end;
  finally
    Lines.Free;
  end;
end;

function TAgentToolRuntime.DoReadFileLines(AArgs: TJSONObject): string;
var
  RelPath, FullPath, Content: string;
  StartLine, EndLine, TotalLines, I, ShownTo, CutLength, MaxBytes: integer;
  BytesRead, FileSize: int64;
  JsonContent: TJSONString;
  Lines: TStringList;
  Truncated: boolean;
begin
  Result := '{"error": "invalid arguments"}';
  if AArgs = nil then
    Exit;

  RelPath := AArgs.Get('path', string.Empty);

  // Model may emit {"": "path"} or {"filename": "path"} when confused
  if (RelPath = string.Empty) and (AArgs.Count = 1) and (AArgs.Names[0] = string.Empty) then
    RelPath := AArgs.Items[0].AsString;

  FullPath := SafePath(RelPath);
  if FullPath = string.Empty then
  begin
    Result := SafePathError;
    Exit;
  end;

  if DirectoryExists(FullPath) then
  begin
    Result := '{"error": "path is a directory, use list_files to see its contents"}';
    Exit;
  end;

  if not FileExists(FullPath) then
  begin
    Result := BuildFileNotFoundError(FullPath, RelPath);
    Exit;
  end;

  if TOS.IsBinaryFile(FullPath) then
  begin
    Result := '{"error": "binary file detected, use open_file with allow_binary=true if needed"}';
    Exit;
  end;

  StartLine := integer(GetIntArg(AArgs, 'start_line', 1));
  EndLine := integer(GetIntArg(AArgs, 'end_line', -1));

  if (StartLine < 1) or ((EndLine >= 0) and (EndLine < StartLine)) then
  begin
    Result := '{"error": "invalid line range"}';
    Exit;
  end;

  // Read the requested range and count lines across the entire file
  if not ReadTextFileSafe(FullPath, Content, feAuto, StartLine, EndLine, 0, TotalLines, BytesRead, FileSize) then
  begin
    Result := '{"error": "cannot read file"}';
    Exit;
  end;

  if StartLine > TotalLines then
  begin
    Result := '{"error": "start_line is beyond the end of the file"}';
    Exit;
  end;

  MaxBytes := FMaxToolOutputBytes;
  if MaxBytes <= 0 then
    MaxBytes := 65536;

  Truncated := Length(UTF8Encode(Content)) > MaxBytes;

  // Truncate the selected range at the configured byte limit
  if Truncated then
  begin
    CutLength := MaxBytes;

    // Avoid cutting a UTF-8 character in the middle
    while (CutLength > 0) and ((Ord(Content[CutLength + 1]) and $C0) = $80) do
      Dec(CutLength);

    Content := Copy(Content, 1, CutLength);
  end;

  // Build the preview from the actual content returned to the model
  Lines := TStringList.Create;
  try
    Lines.Text := Content;
    ShownTo := StartLine + Lines.Count - 1;

    for I := 0 to Lines.Count - 1 do
      AddPreviewLine('=', StartLine + I, Lines[I]);
  finally
    Lines.Free;
  end;

  // Show the same limit marker used by open_file without line parameters
  if Truncated then
    AddPreviewLimitMarker(MaxBytes);

  // Return the actual range and explicitly report truncation
  JsonContent := TJSONString.Create(Content);
  try
    Result := '{"content": ' + JsonContent.AsJSON + ', "total_lines": ' + IntToStr(TotalLines) +
      ', "shown_from": ' + IntToStr(StartLine) + ', "shown_to": ' + IntToStr(ShownTo) + ', "truncated": ' +
      LowerCase(BoolToStr(Truncated, True)) + '}';
  finally
    JsonContent.Free;
  end;
end;

function TAgentToolRuntime.DoReadAgentsMd(AArgs: TJSONObject): string;
const
  MAX_SEARCH_DEPTH = 8;
var
  RelPath, SearchPath, FilePath, Content, Root, DirectoryPath: string;
  Depth, I: integer;
  FoundPath: string;
  Lines: TStringList;
  CutLength, MaxBytes: integer;
  Truncated: boolean;
begin
  Result := '{"error": "invalid arguments"}';
  if AArgs = nil then
    Exit;

  RelPath := NormalizeToolPath(AArgs.Get('path', string.Empty));
  Root := SafePath(string.Empty);
  SearchPath := SafePath(RelPath);

  if (Root = string.Empty) or (SearchPath = string.Empty) then
  begin
    Result := SafePathError;
    Exit;
  end;

  // Check the parent directory when an explicit AGENTS.md path is provided
  if SameText(ExtractFileName(SearchPath), FAgentsFileName) and not DirectoryExists(ExtractFileDir(SearchPath)) then
  begin
    DirectoryPath := ExtractFileDir(RelPath);
    if DirectoryPath = string.Empty then
      DirectoryPath := '.';

    Result := '{"error": ' + ('directory not found: ' + DirectoryPath).ToJSON + '}';
    Exit;
  end;

  Root := IncludeTrailingPathDelimiter(Root);

  // Accept an explicit AGENTS.md path, but reject other files
  if FileExists(SearchPath) then
  begin
    if not SameText(ExtractFileName(SearchPath), FAgentsFileName) then
    begin
      Result := '{"error": ' + ('path is a file, expected directory: ' + RelPath).ToJSON + '}';
      Exit;
    end;

    SearchPath := ExtractFileDir(SearchPath);
  end;

  // Refuse paths outside the workspace
  if Pos(LowerCase(Root), LowerCase(IncludeTrailingPathDelimiter(SearchPath))) <> 1 then
  begin
    Result := SafePathError;
    Exit;
  end;

  // Walk up the tree for the nearest AGENTS.md within the workspace
  FoundPath := string.Empty;
  for Depth := 0 to MAX_SEARCH_DEPTH do
  begin
    FilePath := IncludeTrailingPathDelimiter(SearchPath) + FAgentsFileName;
    if FileExists(FilePath) then
    begin
      FoundPath := FilePath;
      Break;
    end;

    if SameText(ExcludeTrailingPathDelimiter(SearchPath), ExcludeTrailingPathDelimiter(Root)) then
      Break;

    SearchPath := ExcludeTrailingPathDelimiter(ExtractFileDir(SearchPath));
    if (SearchPath = string.Empty) or not DirectoryExists(SearchPath) then
      Break;
  end;

  if FoundPath = string.Empty then
  begin
    Result := '{"found": false, "note": ' + ('no ' + FAgentsFileName + ' found for "' + RelPath + '" within the workspace').ToJSON + '}';
    Exit;
  end;

  if TOS.IsBinaryFile(FoundPath) then
  begin
    Result := '{"found": true, "path": ' + TOS.RelativeToRoot(Root, FoundPath).ToJSON + ', "error": "binary file detected"}';
    Exit;
  end;

  if not ReadTextFileSafe(FoundPath, Content) then
  begin
    Result := '{"found": true, "path": ' + TOS.RelativeToRoot(Root, FoundPath).ToJSON + ', "error": "cannot read file"}';
    Exit;
  end;

  Content := TrimRight(Content);

  // Apply the configured tool output limit
  MaxBytes := FMaxToolOutputBytes;
  if MaxBytes <= 0 then
    MaxBytes := 65536;

  Truncated := Length(UTF8Encode(Content)) > MaxBytes;

  if Truncated then
  begin
    CutLength := MaxBytes;

    // Avoid cutting a UTF-8 character in the middle
    while (CutLength > 0) and ((Ord(Content[CutLength + 1]) and $C0) = $80) do
      Dec(CutLength);

    Content := Copy(Content, 1, CutLength);
  end;

  // Build the preview from the content already read
  Lines := TStringList.Create;
  try
    Lines.Text := Content;
    for I := 0 to Lines.Count - 1 do
    begin
      if FPreview <> string.Empty then
        FPreview := FPreview + LineEnding;

      FPreview := FPreview + '=' + #9 + IntToStr(I + 1) + #9 + Lines[I];
    end;

    if Truncated then
      AddPreviewLimitMarker(MaxBytes);
  finally
    Lines.Free;
  end;

  if Truncated then
    Content := Content + LineEnding + '[file truncated at ' + IntToStr(MaxBytes) + ' bytes]';

  Result := '{"found": true, "path": ' + TOS.RelativeToRoot(Root, FoundPath).ToJSON + ', "content": ' +
    Content.ToJSON + ', "truncated": ' + LowerCase(BoolToStr(Truncated, True)) + '}';
end;

function TAgentToolRuntime.DoWriteFile(AArgs: TJSONObject): string;
const
  MAX_WRITE_BYTES = 16 * 1024 * 1024;
  CONTEXT_LINES = 2;
var
  RelPath, FullPath, Content: string;
  Stream: TFileStream;
  Bytes: TBytes = ();
  OldLines, NewLines: TStringList;
  OldCount, NewCount: integer;
  PrefixCount, SuffixCount: integer;
  FirstContext, LastContext: integer;
  I, LineNumber: integer;
  OldExists: boolean;
begin
  FPreview := string.Empty;
  Result := '{"error": "invalid arguments"}';
  if AArgs = nil then
    Exit;

  RelPath := AArgs.Get('path', '');
  Content := AArgs.Get('content', '');

  if Length(Content) > MAX_WRITE_BYTES then
  begin
    Result := '{"error": "content too large: ' + IntToStr(Length(Content)) + ' bytes, maximum is ' + IntToStr(MAX_WRITE_BYTES) + '"}';
    Exit;
  end;

  FullPath := SafePath(RelPath);
  if FullPath = '' then
  begin
    Result := SafePathError;
    Exit;
  end;

  OldLines := TStringList.Create;
  NewLines := TStringList.Create;
  try
    OldExists := FileExists(FullPath);

    // Read the existing file before overwriting it
    if OldExists then
      OldLines.LoadFromFile(FullPath);

    NewLines.Text := Content;

    OldCount := OldLines.Count;
    NewCount := NewLines.Count;

    // Find unchanged lines at the beginning and at the end
    PrefixCount := 0;
    while (PrefixCount < OldCount) and (PrefixCount < NewCount) and (OldLines[PrefixCount] = NewLines[PrefixCount]) do
      Inc(PrefixCount);

    SuffixCount := 0;
    while (SuffixCount < OldCount - PrefixCount) and (SuffixCount < NewCount - PrefixCount) and
      (OldLines[OldCount - SuffixCount - 1] = NewLines[NewCount - SuffixCount - 1]) do
      Inc(SuffixCount);

    // Build a preview only when the file content has changed
    if (PrefixCount < OldCount) or (PrefixCount < NewCount) then
    begin
      // Include up to two unchanged lines before the modified section
      FirstContext := PrefixCount - CONTEXT_LINES;
      if FirstContext < 0 then
        FirstContext := 0;

      for I := FirstContext to PrefixCount - 1 do
        AddPreviewLine('=', I + 1, OldLines[I]);

      // Show removed lines
      for I := PrefixCount to OldCount - SuffixCount - 1 do
        AddPreviewLine('-', I + 1, OldLines[I]);

      // Show added lines
      for I := PrefixCount to NewCount - SuffixCount - 1 do
        AddPreviewLine('+', I + 1, NewLines[I]);

      // Include up to two unchanged lines after the modified section
      LastContext := SuffixCount;
      if LastContext > CONTEXT_LINES then
        LastContext := CONTEXT_LINES;

      for I := 0 to LastContext - 1 do
      begin
        LineNumber := NewCount - SuffixCount + I + 1;
        AddPreviewLine('=', LineNumber, NewLines[NewCount - SuffixCount + I]);
      end;
    end;

    try
      ForceDirectories(ExtractFileDir(FullPath));
      Stream := TFileStream.Create(FullPath, fmCreate);
      try
        if Length(Content) > 0 then
        begin
          // Explicit copy avoids TBytes(string) cast edge cases
          SetLength(Bytes, Length(Content));
          Move(Content[1], Bytes[0], Length(Content));
          Stream.Write(Bytes[0], Length(Bytes));
        end;
      finally
        Stream.Free;
      end;

      Result := '{"ok": true, "bytes": ' + IntToStr(Length(Content)) + '}';
    except
      on E: Exception do
      begin
        FPreview := string.Empty;
        Result := '{"error": "write failed: ' + StringReplace(E.Message, '"', '\"', [rfReplaceAll]) + '"}';
      end;
    end;
  finally
    OldLines.Free;
    NewLines.Free;
  end;
end;

function TAgentToolRuntime.DoListFiles(AArgs: TJSONObject): string;
var
  RelPath, FullPath: string;
  Items: TStringList;
  Info: TSearchRec;
  Arr: TJSONArray;
  I: integer;
begin
  Result := '{"error": "invalid arguments"}';
  RelPath := '';
  if AArgs <> nil then
    RelPath := AArgs.Get('path', '');
  FullPath := SafePath(RelPath);
  if FullPath = '' then
  begin
    Result := SafePathError;
    Exit;
  end;
  if not DirectoryExists(FullPath) then
  begin
    Result := '{"error": ' + ('directory not found: ' + RelPath).ToJSON + '}';
    Exit;
  end;

  Items := TStringList.Create;
  try
    if FindFirst(IncludeTrailingPathDelimiter(FullPath) + '*', faAnyFile, Info) = 0 then
    try
      repeat
        if (Info.Name <> '.') and (Info.Name <> '..') then
        begin
          if (Info.Attr and faDirectory) <> 0 then
            Items.Add(Info.Name + '/')
          else
            Items.Add(Info.Name);
        end;
      until FindNext(Info) <> 0;
    finally
      FindClose(Info);
    end;
    Items.Sort;

    // Build a separate preview from the collected entries
    AddPreviewText(Items.Text);

    Arr := TJSONArray.Create;
    try
      for I := 0 to Items.Count - 1 do
        Arr.Add(Items[I]);
      // Report local instruction file so the model can load it explicitly
      if FLoadAgentsMd and FileExists(IncludeTrailingPathDelimiter(FullPath) + FAgentsFileName) then
        Result := '{"files": ' + Arr.AsJSON + ', "agents_md": ' + FAgentsFileName.ToJSON + '}'
      else
        Result := '{"files": ' + Arr.AsJSON + '}';
    finally
      Arr.Free;
    end;
  finally
    Items.Free;
  end;
end;

function TAgentToolRuntime.DoOpenFile(AArgs: TJSONObject): string;
var
  AdaptedArgs: TJSONObject;
  StartLineValue, LineCountValue, EndLineValue: int64;
  StartLine, EndLine: integer;
  HasStartLine, HasLineCount, HasEndLine: boolean;

  function FindInteger(const AName: string; out AValue: int64): boolean;
  var
    Index: integer;
  begin
    Result := False;

    for Index := 0 to AArgs.Count - 1 do
      if SameText(AArgs.Names[Index], AName) then
      begin
        AValue := GetIntArg(AArgs, AArgs.Names[Index], 0);
        Result := True;
        Exit;
      end;
  end;

begin
  Result := '{"error": "invalid arguments"}';

  if (AArgs = nil) or (AArgs.Find('path') = nil) then
    Exit;

  HasStartLine := FindInteger('start_line', StartLineValue);
  HasLineCount := FindInteger('line_count', LineCountValue);
  HasEndLine := FindInteger('end_line', EndLineValue);

  // Without line range parameters, read the file using the byte-limited reader
  if not (HasStartLine or HasLineCount or HasEndLine) then
  begin
    Result := DoReadFile(AArgs);
    Exit;
  end;

  if not HasStartLine then
    StartLineValue := 1;

  if (StartLineValue < 1) or (StartLineValue > High(integer)) then
  begin
    Result := '{"error": "start_line must be between 1 and the supported integer limit"}';
    Exit;
  end;

  StartLine := integer(StartLineValue);
  EndLine := -1;

  // An explicit end_line takes priority over line_count
  if HasEndLine then
  begin
    if (EndLineValue < StartLineValue) or (EndLineValue > High(integer)) then
    begin
      Result := '{"error": "end_line must be greater than or equal to start_line"}';
      Exit;
    end;

    EndLine := integer(EndLineValue);
  end
  else if HasLineCount then
  begin
    if LineCountValue < 1 then
    begin
      Result := '{"error": "line_count must be greater than zero"}';
      Exit;
    end;

    EndLineValue := StartLineValue + LineCountValue - 1;

    if EndLineValue > High(integer) then
    begin
      Result := '{"error": "requested line range exceeds the supported integer limit"}';
      Exit;
    end;

    EndLine := integer(EndLineValue);
  end;

  // Reuse the existing safe line reader
  AdaptedArgs := TJSONObject.Create;
  try
    AdaptedArgs.Add('path', AArgs.Get('path', string.Empty));
    AdaptedArgs.Add('start_line', StartLine);
    AdaptedArgs.Add('end_line', EndLine);

    Result := DoReadFileLines(AdaptedArgs);
  finally
    AdaptedArgs.Free;
  end;
end;

function TAgentToolRuntime.DoEditFile(AArgs: TJSONObject): string;
type
  TStringArray = array of string;

  TLineInfo = record
    TextStart: integer;
    TextLength: integer;
    EolLength: integer;
  end;

  TLineInfoArray = array of TLineInfo;
var
  RelPath, FullPath, Content, OldStr, NewStr, FileLineBreak: string;
  ReplaceAll: boolean;
  P, SecondPos, Count: integer;
  Lines, OldLines: TStringArray;
  LinesInfo, OldLinesInfo: TLineInfoArray;
  I, J, OldIndent, MatchCount: integer;
  MatchStart, MatchEnd: integer;
  CandidateIndent: integer;
  CandidateEOL, IndentPrefix: string;
  NewContent, OldContent: string;
  PreviewOldLines, PreviewNewLines: TStringList;
  OldLineCount, NewLineCount: integer;
  PrefixCount, SuffixCount: integer;
  FirstContext, LastContext, LineNumber: integer;

  procedure ParseLines(const AText: string; out ATexts: TStringArray; out AInfo: TLineInfoArray);
  var
    PosIndex, LineStart, LineIndex, EolLen: integer;
  begin
    ATexts := nil;
    AInfo := nil;
    SetLength(ATexts, 0);
    SetLength(AInfo, 0);

    PosIndex := 1;

    while PosIndex <= Length(AText) do
    begin
      LineStart := PosIndex;

      while (PosIndex <= Length(AText)) and not (AText[PosIndex] in [#10, #13]) do
        Inc(PosIndex);

      LineIndex := Length(ATexts);
      SetLength(ATexts, LineIndex + 1);
      SetLength(AInfo, LineIndex + 1);

      ATexts[LineIndex] := Copy(AText, LineStart, PosIndex - LineStart);

      AInfo[LineIndex].TextStart := LineStart;
      AInfo[LineIndex].TextLength := PosIndex - LineStart;
      AInfo[LineIndex].EolLength := 0;

      if PosIndex <= Length(AText) then
      begin
        EolLen := 1;

        if (AText[PosIndex] = #13) and (PosIndex < Length(AText)) and (AText[PosIndex + 1] = #10) then
          EolLen := 2;

        AInfo[LineIndex].EolLength := EolLen;
        Inc(PosIndex, EolLen);
      end;
    end;
  end;

  function GetCommonIndent(const ALines: TStringArray; AStartIndex, ALineCount: integer): integer;
  var
    LineIndex, CharIndex, LineIndent: integer;
  begin
    Result := MaxInt;

    for LineIndex := AStartIndex to AStartIndex + ALineCount - 1 do
    begin
      if Trim(ALines[LineIndex]) = '' then
        Continue;

      LineIndent := 0;

      for CharIndex := 1 to Length(ALines[LineIndex]) do
      begin
        if not (ALines[LineIndex][CharIndex] in [' ', #9]) then
          Break;

        Inc(LineIndent);
      end;

      if LineIndent < Result then
        Result := LineIndent;
    end;

    if Result = MaxInt then
      Result := 0;
  end;

  function NormalizeLine(const ALine: string; AIndent: integer): string;
  begin
    if Trim(ALine) = '' then
      Exit('');

    Result := Copy(ALine, AIndent + 1, MaxInt);
  end;

  function GetIndentPrefix(const ALines: TStringArray; AStartIndex, ALineCount, AIndent: integer): string;
  var
    LineIndex: integer;
  begin
    Result := '';

    for LineIndex := AStartIndex to AStartIndex + ALineCount - 1 do
    begin
      if Trim(ALines[LineIndex]) = '' then
        Continue;

      Result := Copy(ALines[LineIndex], 1, AIndent);
      Exit;
    end;
  end;

  function HasTrailingLineBreak(const AText: string): boolean;
  begin
    Result := (AText <> '') and (AText[Length(AText)] in [#10, #13]);
  end;

  function BuildIndentedReplacement(const AText, AIndentPrefix, ALineBreak: string): string;
  var
    ReplacementLines: TStringArray;
    ReplacementInfo: TLineInfoArray;
    LineIndex, ReplacementIndent: integer;
  begin
    Result := '';

    ParseLines(AText, ReplacementLines, ReplacementInfo);
    ReplacementIndent := GetCommonIndent(ReplacementLines, 0, Length(ReplacementLines));

    for LineIndex := 0 to Length(ReplacementLines) - 1 do
    begin
      if Trim(ReplacementLines[LineIndex]) <> '' then
        Result := Result + AIndentPrefix + Copy(ReplacementLines[LineIndex], ReplacementIndent + 1, MaxInt)
      else
        Result := Result + ReplacementLines[LineIndex];

      if ReplacementInfo[LineIndex].EolLength > 0 then
        Result := Result + ALineBreak;
    end;
  end;

begin
  FPreview := string.Empty;
  Result := '{"error": "invalid arguments"}';

  if AArgs = nil then
    Exit;

  RelPath := AArgs.Get('path', '');

  // Model may emit {"": "path"} or {"filename": "path"} when confused
  if (RelPath = '') and (AArgs.Count = 1) and (AArgs.Names[0] = '') then
    RelPath := AArgs.Items[0].AsString;

  OldStr := AArgs.Get('old_string', '');
  NewStr := AArgs.Get('new_string', '');
  ReplaceAll := GetBoolArg(AArgs, 'replace_all', False);

  if OldStr = '' then
  begin
    Result := '{"error": "old_string is required"}';
    Exit;
  end;

  FullPath := SafePath(RelPath);

  if FullPath = '' then
  begin
    Result := SafePathError;
    Exit;
  end;

  if not FileExists(FullPath) then
  begin
    Result := BuildFileNotFoundError(FullPath, RelPath);
    Exit;
  end;

  if TOS.IsBinaryFile(FullPath) then
  begin
    Result := '{"error": "binary file detected, cannot edit binary files"}';
    Exit;
  end;

  if not ReadTextFileSafe(FullPath, Content) then
  begin
    Result := '{"error": "cannot read file"}';
    Exit;
  end;

  OldContent := Content;

  // Normalize only replacement strings, preserving untouched file content
  FileLineBreak := Content.DetectTextLineBreak;
  OldStr := OldStr.NormalizeTextLineBreaks(FileLineBreak);
  NewStr := NewStr.NormalizeTextLineBreaks(FileLineBreak);

  P := Pos(OldStr, Content);

  if P = 0 then
  begin
    // Try matching the block while ignoring its common indentation
    ParseLines(Content, Lines, LinesInfo);
    ParseLines(OldStr, OldLines, OldLinesInfo);

    if (Length(OldLines) = 0) or (GetCommonIndent(OldLines, 0, Length(OldLines)) = 0) and (Trim(OldLines[0]) = '') then
    begin
      Result := '{"error": "old_string not found"}';
      Exit;
    end;

    OldIndent := GetCommonIndent(OldLines, 0, Length(OldLines));

    MatchCount := 0;
    MatchStart := 0;
    MatchEnd := 0;
    IndentPrefix := '';
    CandidateEOL := FileLineBreak;

    for I := 0 to Length(Lines) - Length(OldLines) do
    begin
      CandidateIndent := GetCommonIndent(Lines, I, Length(OldLines));

      // Compare each line after removing the block's common indentation
      for J := 0 to Length(OldLines) - 1 do
      begin
        if NormalizeLine(OldLines[J], OldIndent) <> NormalizeLine(Lines[I + J], CandidateIndent) then
          Break;
      end;

      if J < Length(OldLines) then
        Continue;

      // A trailing line break in old_string must also exist in the file
      if HasTrailingLineBreak(OldStr) and (LinesInfo[I + Length(OldLines) - 1].EolLength = 0) then
        Continue;

      Inc(MatchCount);

      if MatchCount > 1 then
        Break;

      MatchStart := LinesInfo[I].TextStart;

      MatchEnd :=
        LinesInfo[I + Length(OldLines) - 1].TextStart + LinesInfo[I + Length(OldLines) - 1].TextLength;

      if HasTrailingLineBreak(OldStr) then
        Inc(MatchEnd,
          LinesInfo[I + Length(OldLines) - 1].EolLength);

      IndentPrefix := GetIndentPrefix(Lines, I, Length(OldLines), CandidateIndent);

      // Use the line ending of the matched block
      for J := I to I + Length(OldLines) - 1 do
      begin
        if LinesInfo[J].EolLength > 0 then
        begin
          CandidateEOL := Copy(Content, LinesInfo[J].TextStart + LinesInfo[J].TextLength, LinesInfo[J].EolLength);
          Break;
        end;
      end;
    end;

    if MatchCount > 1 then
    begin
      Result := '{"error": "old_string is ambiguous after indentation normalization"}';
      Exit;
    end;

    if MatchCount = 0 then
    begin
      Result := '{"error": "old_string not found"}';
      Exit;
    end;

    // Adjust the replacement block to the indentation of the matched block
    NewContent := BuildIndentedReplacement(NewStr.NormalizeTextLineBreaks(CandidateEOL), IndentPrefix, CandidateEOL);

    Delete(Content, MatchStart, MatchEnd - MatchStart);
    Insert(NewContent, Content, MatchStart);

    Count := 1;
  end
  else
  begin
    Count := 0;

    if ReplaceAll then
    begin
      P := Pos(OldStr, Content);

      while P > 0 do
      begin
        Inc(Count);
        P := Pos(OldStr, Content, P + Length(OldStr));
      end;

      Content := StringReplace(Content, OldStr, NewStr, [rfReplaceAll]);
    end
    else
    begin
      SecondPos := Pos(OldStr, Copy(Content, P + 1, MaxInt));

      if SecondPos > 0 then
      begin
        Result := '{"error": "old_string is ambiguous, occurs multiple times, provide more context or set replace_all=true"}';
        Exit;
      end;

      Delete(Content, P, Length(OldStr));
      Insert(NewStr, Content, P);
      Count := 1;
    end;
  end;

  // Build a preview of the actual file changes
  FPreview := string.Empty;
  PreviewOldLines := TStringList.Create;
  PreviewNewLines := TStringList.Create;
  try
    PreviewOldLines.Text := OldContent;
    PreviewNewLines.Text := Content;

    OldLineCount := PreviewOldLines.Count;
    NewLineCount := PreviewNewLines.Count;

    PrefixCount := 0;
    while (PrefixCount < OldLineCount) and (PrefixCount < NewLineCount) and (PreviewOldLines[PrefixCount] =
        PreviewNewLines[PrefixCount]) do
      Inc(PrefixCount);

    SuffixCount := 0;
    while (SuffixCount < OldLineCount - PrefixCount) and (SuffixCount < NewLineCount - PrefixCount) and
      (PreviewOldLines[OldLineCount - SuffixCount - 1] = PreviewNewLines[NewLineCount - SuffixCount - 1]) do
      Inc(SuffixCount);

    if (PrefixCount < OldLineCount) or (PrefixCount < NewLineCount) then
    begin
      // Include up to two unchanged lines before the modified section
      FirstContext := PrefixCount - 2;
      if FirstContext < 0 then
        FirstContext := 0;

      for I := FirstContext to PrefixCount - 1 do
        AddPreviewLine('=', I + 1, PreviewOldLines[I]);

      // Show removed lines
      for I := PrefixCount to OldLineCount - SuffixCount - 1 do
        AddPreviewLine('-', I + 1, PreviewOldLines[I]);

      // Show added lines
      for I := PrefixCount to NewLineCount - SuffixCount - 1 do
        AddPreviewLine('+', I + 1, PreviewNewLines[I]);

      // Include up to two unchanged lines after the modified section
      LastContext := SuffixCount;
      if LastContext > 2 then
        LastContext := 2;

      for I := 0 to LastContext - 1 do
      begin
        LineNumber := NewLineCount - SuffixCount + I + 1;
        AddPreviewLine('=', LineNumber, PreviewNewLines[NewLineCount - SuffixCount + I]);
      end;
    end;
  finally
    PreviewOldLines.Free;
    PreviewNewLines.Free;
  end;

  if not WriteTextFileSafe(FullPath, Content) then
  begin
    FPreview := string.Empty;
    Result := '{"error": "cannot write file"}';
    Exit;
  end;

  Result := '{"ok": true, "replaced": ' + IntToStr(Count) + '}';
end;

function TAgentToolRuntime.DoInsertCode(AArgs: TJSONObject): string;
const
  MAX_WRITE_BYTES = 16 * 1024 * 1024;
  CONTEXT_LINES = 2;
var
  RelPath, FullPath, Content: string;
  Line: integer;
  Lines, InsertLines, OldLines: TStringList;
  OldCount, NewCount: integer;
  PrefixCount, SuffixCount: integer;
  FirstContext, LastContext: integer;
  I, LineNumber: integer;
begin
  FPreview := string.Empty;
  Result := '{"error": "invalid arguments"}';
  if AArgs = nil then
    Exit;

  RelPath := AArgs.Get('path', '');
  Content := AArgs.Get('content', '');

  if AArgs.Find('line') = nil then
  begin
    Result := '{"error": "line is required"}';
    Exit;
  end;

  Line := AArgs.Get('line', 0);
  if (Line < 1) then
  begin
    Result := '{"error": "line must be greater than zero"}';
    Exit;
  end;

  FullPath := SafePath(RelPath);
  if FullPath = '' then
  begin
    Result := SafePathError;
    Exit;
  end;

  if not FileExists(FullPath) then
  begin
    Result := BuildFileNotFoundError(FullPath, RelPath);
    Exit;
  end;

  if TOS.IsBinaryFile(FullPath) then
  begin
    Result := '{"error": "binary file detected, cannot edit binary files"}';
    Exit;
  end;

  Lines := TStringList.Create;
  InsertLines := TStringList.Create;
  OldLines := TStringList.Create;
  try
    if not ReadTextFileSafe(FullPath, Content) then
    begin
      Result := '{"error": "cannot read file"}';
      Exit;
    end;

    // Keep the original insertion text separate from the file content
    InsertLines.Text := AArgs.Get('content', '');

    Lines.Text := Content;
    OldLines.Assign(Lines);

    if Line > Lines.Count + 1 then
    begin
      Result := '{"error": "line is beyond the end of the file"}';
      Exit;
    end;

    // Insert new lines at the requested 1-based position
    for I := 0 to InsertLines.Count - 1 do
      Lines.Insert(Line - 1 + I, InsertLines[I]);

    Content := Lines.Text;
    if Length(Content) > MAX_WRITE_BYTES then
    begin
      Result := '{"error": "content too large"}';
      Exit;
    end;

    // Build a preview of the actual file changes
    OldCount := OldLines.Count;
    NewCount := Lines.Count;

    PrefixCount := 0;
    while (PrefixCount < OldCount) and (PrefixCount < NewCount) and (OldLines[PrefixCount] = Lines[PrefixCount]) do
      Inc(PrefixCount);

    SuffixCount := 0;
    while (SuffixCount < OldCount - PrefixCount) and (SuffixCount < NewCount - PrefixCount) and
      (OldLines[OldCount - SuffixCount - 1] = Lines[NewCount - SuffixCount - 1]) do
      Inc(SuffixCount);

    if (PrefixCount < OldCount) or (PrefixCount < NewCount) then
    begin
      FirstContext := PrefixCount - CONTEXT_LINES;
      if FirstContext < 0 then
        FirstContext := 0;

      for I := FirstContext to PrefixCount - 1 do
        AddPreviewLine('=', I + 1, OldLines[I]);

      for I := PrefixCount to OldCount - SuffixCount - 1 do
        AddPreviewLine('-', I + 1, OldLines[I]);

      for I := PrefixCount to NewCount - SuffixCount - 1 do
        AddPreviewLine('+', I + 1, Lines[I]);

      LastContext := SuffixCount;
      if LastContext > CONTEXT_LINES then
        LastContext := CONTEXT_LINES;

      for I := 0 to LastContext - 1 do
      begin
        LineNumber := NewCount - SuffixCount + I + 1;
        AddPreviewLine('=', LineNumber, Lines[NewCount - SuffixCount + I]);
      end;
    end;

    if not WriteTextFileSafe(FullPath, Content) then
    begin
      FPreview := string.Empty;
      Result := '{"error": "cannot write file"}';
      Exit;
    end;

    Result := '{"ok": true, "inserted_lines": ' + IntToStr(InsertLines.Count) + '}';
  finally
    OldLines.Free;
    InsertLines.Free;
    Lines.Free;
  end;
end;

function TAgentToolRuntime.DoReplaceRange(AArgs: TJSONObject): string;
const
  MAX_WRITE_BYTES = 16 * 1024 * 1024;
  CONTEXT_LINES = 2;
var
  RelPath, FullPath, Content: string;
  StartLine, EndLine: integer;
  Lines, ReplaceLines, OldLines: TStringList;
  OldCount, NewCount: integer;
  PrefixCount, SuffixCount: integer;
  FirstContext, LastContext: integer;
  I, LineNumber: integer;
begin
  FPreview := string.Empty;
  Result := '{"error": "invalid arguments"}';
  if AArgs = nil then
    Exit;

  RelPath := AArgs.Get('path', '');
  Content := AArgs.Get('content', '');

  if (AArgs.Find('start_line') = nil) or (AArgs.Find('end_line') = nil) then
  begin
    Result := '{"error": "start_line and end_line are required"}';
    Exit;
  end;

  StartLine := AArgs.Get('start_line', 0);
  EndLine := AArgs.Get('end_line', 0);

  if (StartLine < 1) or (EndLine < StartLine) then
  begin
    Result := '{"error": "invalid line range"}';
    Exit;
  end;

  FullPath := SafePath(RelPath);
  if FullPath = '' then
  begin
    Result := SafePathError;
    Exit;
  end;

  if not FileExists(FullPath) then
  begin
    Result := BuildFileNotFoundError(FullPath, RelPath);
    Exit;
  end;

  if TOS.IsBinaryFile(FullPath) then
  begin
    Result := '{"error": "binary file detected, cannot edit binary files"}';
    Exit;
  end;

  Lines := TStringList.Create;
  ReplaceLines := TStringList.Create;
  OldLines := TStringList.Create;
  try
    if not ReadTextFileSafe(FullPath, Content) then
    begin
      Result := '{"error": "cannot read file"}';
      Exit;
    end;

    // Keep replacement text separate from the original file content
    ReplaceLines.Text := AArgs.Get('content', '');

    Lines.Text := Content;
    OldLines.Assign(Lines);

    if EndLine > Lines.Count then
    begin
      Result := '{"error": "end_line is beyond the end of the file"}';
      Exit;
    end;

    // Remove the requested inclusive line range
    for I := EndLine - 1 downto StartLine - 1 do
      Lines.Delete(I);

    // Insert replacement lines at the original start position
    for I := 0 to ReplaceLines.Count - 1 do
      Lines.Insert(StartLine - 1 + I, ReplaceLines[I]);

    Content := Lines.Text;
    if Length(Content) > MAX_WRITE_BYTES then
    begin
      Result := '{"error": "content too large"}';
      Exit;
    end;

    // Build a preview of the actual file changes
    OldCount := OldLines.Count;
    NewCount := Lines.Count;

    PrefixCount := 0;
    while (PrefixCount < OldCount) and (PrefixCount < NewCount) and (OldLines[PrefixCount] = Lines[PrefixCount]) do
      Inc(PrefixCount);

    SuffixCount := 0;
    while (SuffixCount < OldCount - PrefixCount) and (SuffixCount < NewCount - PrefixCount) and
      (OldLines[OldCount - SuffixCount - 1] = Lines[NewCount - SuffixCount - 1]) do
      Inc(SuffixCount);

    if (PrefixCount < OldCount) or (PrefixCount < NewCount) then
    begin
      FirstContext := PrefixCount - CONTEXT_LINES;
      if FirstContext < 0 then
        FirstContext := 0;

      for I := FirstContext to PrefixCount - 1 do
        AddPreviewLine('=', I + 1, OldLines[I]);

      for I := PrefixCount to OldCount - SuffixCount - 1 do
        AddPreviewLine('-', I + 1, OldLines[I]);

      for I := PrefixCount to NewCount - SuffixCount - 1 do
        AddPreviewLine('+', I + 1, Lines[I]);

      LastContext := SuffixCount;
      if LastContext > CONTEXT_LINES then
        LastContext := CONTEXT_LINES;

      for I := 0 to LastContext - 1 do
      begin
        LineNumber := NewCount - SuffixCount + I + 1;
        AddPreviewLine('=', LineNumber, Lines[NewCount - SuffixCount + I]);
      end;
    end;

    if not WriteTextFileSafe(FullPath, Content) then
    begin
      FPreview := string.Empty;
      Result := '{"error": "cannot write file"}';
      Exit;
    end;

    Result := '{"ok": true, "replaced_lines": ' + IntToStr(EndLine - StartLine + 1) + ', "inserted_lines": ' +
      IntToStr(ReplaceLines.Count) + '}';
  finally
    OldLines.Free;
    ReplaceLines.Free;
    Lines.Free;
  end;
end;

function TAgentToolRuntime.DoApplyPatch(AArgs: TJSONObject): string;
const
  MAX_WRITE_BYTES = 16 * 1024 * 1024;
  MAX_PREVIEW_DIFF_CELLS = 2000000;
type
  TIntArray = array of integer;
  TIntArrayArray = array of TIntArray;

  TPreviewLine = record
    Kind: char;
    OldIndex: integer;
    NewIndex: integer;
  end;

  TPreviewLineArray = array of TPreviewLine;
var
  RelPath: string = '';
  FullPath: string = '';
  Patch: string = '';
  FileContent: string = '';
  PatchPath: string = '';
  PatchMovePath: string = '';
  MovePathFull: string = '';
  ExpectedPath: string = '';
  PatchLine: string = '';
  ErrorMsg: string = '';
  TmpText: string = '';
  OrigLineBreak: string = #10;
  PatchOperation: string = '';
  Lines: TStringList = nil;
  PatchLines: TStringList = nil;
  NewLines: TStringList = nil;
  OldBlock: TStringList = nil;
  NewBlock: TStringList = nil;
  Regex: TRegExpr = nil;
  I: integer = 0;
  HunkCount: integer = 0;
  IsCodexPatch: boolean = False;
  NoNewlineAtEOF: boolean = False;
  ResultNoNewlineAtEOF: boolean = False;
  IsHybridPatch: boolean = False;
  HasMove: boolean = False;
  IsPureMove: boolean = False;

  function DetectLineBreak(const S: string): string;
  begin
    if Pos(#13#10, S) > 0 then
      Result := #13#10
    else if Pos(#13, S) > 0 then
      Result := #13
    else
      Result := #10;
  end;

  function NormalizeLineBreaks(const S, TargetBreak: string): string;
  begin
    Result := StringReplace(S, #13#10, #10, [rfReplaceAll]);
    Result := StringReplace(Result, #13, #10, [rfReplaceAll]);
    if TargetBreak = #13#10 then
      Result := StringReplace(Result, #10, #13#10, [rfReplaceAll])
    else if TargetBreak = #13 then
      Result := StringReplace(Result, #10, #13, [rfReplaceAll]);
  end;

  // Compares paths using platform-specific case rules.
  function SamePath(const A, B: string): boolean;
  begin
    {$IFDEF MSWINDOWS}
    Result := SameText(A, B);
    {$ELSE}
    Result := SameStr(A, B);
    {$ENDIF}
  end;

  // Removes one trailing line break if present.
  function StripTrailingNewline(const S: string): string;
  begin
    Result := S;
    if (Length(Result) >= 2) and (Copy(Result, Length(Result) - 1, 2) = #13#10) then
      Delete(Result, Length(Result) - 1, 2)
    else if (Length(Result) >= 1) and (Result[Length(Result)] in [#10, #13]) then
      Delete(Result, Length(Result), 1);
  end;

  // Builds a compact preview from the actual source and resulting lines.
  procedure BuildPatchPreview(AOldLines, ANewLines: TStringList; AIncludeContext: boolean);
  var
    V: TIntArray = ();
    Trace: TIntArrayArray = ();
    Operations: TPreviewLineArray = ();
    IncludeLine: array of boolean = ();
    PrevV: TIntArray = ();
    N, M, MaxD, Offset, D, K, X, Y: integer;
    PrevK, PrevX, PrevY, FoundD: integer;
    TraceCells, I, J: integer;
    OpCount, ContextCount, LineNumber: integer;
    DiffFound, UseFallback: boolean;
    PreviewLine: string;

    procedure AddOperation(AKind: char; AOldIndex, ANewIndex: integer);
    begin
      SetLength(Operations, Length(Operations) + 1);
      Operations[High(Operations)].Kind := AKind;
      Operations[High(Operations)].OldIndex := AOldIndex;
      Operations[High(Operations)].NewIndex := ANewIndex;
    end;

    procedure AppendPreviewLine(AKind: char; ALineNumber: integer; const AText: string);
    var
      S: string;
    begin
      S := AKind + #9 + IntToStr(ALineNumber) + #9 + AText + LineEnding;

      FPreview := FPreview + S;
    end;

  begin
    FPreview := string.Empty;
    N := AOldLines.Count;
    M := ANewLines.Count;

    if (N = 0) and (M = 0) then
      Exit;

    SetLength(Operations, 0);
    UseFallback := False;

    // Myers shortest edit script.
    MaxD := N + M;
    TraceCells := 0;
    FoundD := -1;
    DiffFound := False;

    // Avoid allocating oversized Myers buffers for very large files.
    if MaxD > 100000 then
      UseFallback := True
    else
    begin
      Offset := MaxD + 1;
      SetLength(V, MaxD * 2 + 3);
      V[Offset + 1] := 0;
      SetLength(Trace, MaxD + 1);

      for D := 0 to MaxD do
      begin
        // Check the trace memory budget before processing this edit distance.
        if TraceCells + Length(V) > MAX_PREVIEW_DIFF_CELLS then
        begin
          UseFallback := True;
          Break;
        end;

        K := -D;
        while K <= D do
        begin
          if (K = -D) or ((K <> D) and (V[Offset + K - 1] < V[Offset + K + 1])) then
            X := V[Offset + K + 1]
          else
            X := V[Offset + K - 1] + 1;

          Y := X - K;

          while (X < N) and (Y < M) and (AOldLines[X] = ANewLines[Y]) do
          begin
            Inc(X);
            Inc(Y);
          end;

          V[Offset + K] := X;

          if (X >= N) and (Y >= M) then
          begin
            FoundD := D;
            DiffFound := True;
            Break;
          end;

          // Myers processes only diagonals with matching parity.
          Inc(K, 2);
        end;

        TraceCells := TraceCells + Length(V);
        Trace[D] := Copy(V);

        if DiffFound then
          Break;
      end;
    end;

    if not DiffFound then
      UseFallback := True;

    if UseFallback then
    begin
      // Use a bounded-memory replacement preview for unusually large diffs.
      for I := 0 to N - 1 do
        AddOperation('-', I, -1);

      for I := 0 to M - 1 do
        AddOperation('+', -1, I);
    end
    else
    begin
      // Reconstruct the edit script from the saved search states.
      X := N;
      Y := M;

      for D := FoundD downto 1 do
      begin
        PrevV := Trace[D - 1];
        K := X - Y;

        if (K = -D) or ((K <> D) and (PrevV[Offset + K - 1] < PrevV[Offset + K + 1])) then
          PrevK := K + 1
        else
          PrevK := K - 1;

        PrevX := PrevV[Offset + PrevK];
        PrevY := PrevX - PrevK;

        while (X > PrevX) and (Y > PrevY) do
        begin
          AddOperation('=', X - 1, Y - 1);
          Dec(X);
          Dec(Y);
        end;

        if X = PrevX then
        begin
          AddOperation('+', -1, Y - 1);
          Dec(Y);
        end
        else
        begin
          AddOperation('-', X - 1, -1);
          Dec(X);
        end;
      end;

      while (X > 0) and (Y > 0) do
      begin
        AddOperation('=', X - 1, Y - 1);
        Dec(X);
        Dec(Y);
      end;

      while X > 0 do
      begin
        AddOperation('-', X - 1, -1);
        Dec(X);
      end;

      while Y > 0 do
      begin
        AddOperation('+', -1, Y - 1);
        Dec(Y);
      end;

      // Reverse the operations into their original order.
      for I := 0 to (Length(Operations) div 2) - 1 do
      begin
        J := Length(Operations) - I - 1;
        PrevX := Operations[I].OldIndex;
        PrevY := Operations[I].NewIndex;
        PrevK := Ord(Operations[I].Kind);

        Operations[I] := Operations[J];
        Operations[J].OldIndex := PrevX;
        Operations[J].NewIndex := PrevY;
        Operations[J].Kind := Chr(PrevK);
      end;
    end;

    OpCount := Length(Operations);
    SetLength(IncludeLine, OpCount);

    if not AIncludeContext then
    begin
      for I := 0 to OpCount - 1 do
        IncludeLine[I] := Operations[I].Kind <> '=';
    end
    else
    begin
      // Include two unchanged lines around each changed block.
      for I := 0 to OpCount - 1 do
      begin
        if Operations[I].Kind = '=' then
          Continue;

        IncludeLine[I] := True;

        ContextCount := 0;
        J := I - 1;
        while (J >= 0) and (ContextCount < 2) and (Operations[J].Kind = '=') do
        begin
          IncludeLine[J] := True;
          Inc(ContextCount);
          Dec(J);
        end;

        ContextCount := 0;
        J := I + 1;
        while (J < OpCount) and (ContextCount < 2) and (Operations[J].Kind = '=') do
        begin
          IncludeLine[J] := True;
          Inc(ContextCount);
          Inc(J);
        end;
      end;
    end;

    for I := 0 to OpCount - 1 do
    begin
      if not IncludeLine[I] then
        Continue;

      case Operations[I].Kind of
        '=':
        begin
          LineNumber := Operations[I].OldIndex + 1;
          PreviewLine := AOldLines[Operations[I].OldIndex];
        end;
        '-':
        begin
          LineNumber := Operations[I].OldIndex + 1;
          PreviewLine := AOldLines[Operations[I].OldIndex];
        end;
        '+':
        begin
          LineNumber := Operations[I].NewIndex + 1;
          PreviewLine := ANewLines[Operations[I].NewIndex];
        end;
        else
          Continue;
      end;

      AppendPreviewLine(Operations[I].Kind, LineNumber, PreviewLine);
    end;
  end;

  // Returns True when S ends with a line break.
  function HasTrailingNewline(const S: string): boolean;
  begin
    Result := (Length(S) > 0) and (S[Length(S)] in [#10, #13]);
  end;

  // Escapes an arbitrary string as a JSON string literal.
  function JSONQuote(const S: string): string;
  var
    Tmp: TJSONString = nil;
  begin
    Tmp := TJSONString.Create(S);
    try
      Result := Tmp.AsJSON;
    finally
      Tmp.Free;
    end;
  end;

  // Extracts the target path and operation from the patch header.
  function ExtractCodexPatchPath(const APatch: string; out APath: string; out AIsCodexPatch: boolean;
    out AIsHybridPatch: boolean; out AOperation: string; out AMovePath: string): boolean;
  var
    TempLines: TStringList = nil;
    LI: integer = 0;
    LineText: string = '';
    OldPath: string = '';
    NewPath: string = '';
    MoveToPath: string = '';
    HasOperation: boolean = False;
    HasMoveTo: boolean = False;
  begin
    Result := False;
    APath := string.Empty;
    AMovePath := string.Empty;
    AOperation := string.Empty;
    AIsCodexPatch := False;
    AIsHybridPatch := False;

    TempLines := TStringList.Create;
    try
      TempLines.Text := NormalizeLineBreaks(APatch, #10);

      for LI := 0 to TempLines.Count - 1 do
      begin
        LineText := Trim(TempLines[LI]);
        if LineText = string.Empty then
          Continue;
        // Any Codex operation marker identifies the format; markers may be reordered.
        AIsCodexPatch := (LineText = '*** Begin Patch') or (Copy(LineText, 1, Length('*** Update File: ')) =
          '*** Update File: ') or (Copy(LineText, 1, Length('*** Add File: ')) = '*** Add File: ') or
          (Copy(LineText, 1, Length('*** Delete File: ')) = '*** Delete File: ');
        Break;
      end;

      if not AIsCodexPatch then
      begin
        // Unified diff always updates an existing file.
        AOperation := 'update';
        Exit(True);
      end;

      for LI := 0 to TempLines.Count - 1 do
      begin
        LineText := Trim(TempLines[LI]);

        if (Copy(LineText, 1, Length('*** Update File: ')) = '*** Update File: ') or
          (Copy(LineText, 1, Length('*** Add File: ')) = '*** Add File: ') or
          (Copy(LineText, 1, Length('*** Delete File: ')) = '*** Delete File: ') then
        begin
          if HasOperation then
            Exit;

          HasOperation := True;

          if Copy(LineText, 1, Length('*** Update File: ')) = '*** Update File: ' then
          begin
            AOperation := 'update';
            APath := Trim(Copy(LineText, Length('*** Update File: ') + 1, MaxInt));
          end
          else if Copy(LineText, 1, Length('*** Add File: ')) = '*** Add File: ' then
          begin
            AOperation := 'add';
            APath := Trim(Copy(LineText, Length('*** Add File: ') + 1, MaxInt));
          end
          else
          begin
            AOperation := 'delete';
            APath := Trim(Copy(LineText, Length('*** Delete File: ') + 1, MaxInt));
          end;
        end
        else if Copy(LineText, 1, Length('*** Move to: ')) = '*** Move to: ' then
        begin
          // Move is only valid together with Update File.
          if not HasOperation or (AOperation <> 'update') then
            Exit;

          if HasMoveTo then
            Exit;

          MoveToPath := Trim(Copy(LineText, Length('*** Move to: ') + 1, MaxInt));
          if MoveToPath = string.Empty then
            Exit;

          HasMoveTo := True;
        end
        else if Copy(LineText, 1, 4) = '--- ' then
          OldPath := Trim(Copy(LineText, 5, MaxInt))
        else if Copy(LineText, 1, 4) = '+++ ' then
          NewPath := Trim(Copy(LineText, 5, MaxInt));
      end;

      if HasOperation then
      begin
        AMovePath := MoveToPath;
        // Unified diff headers inside a Codex operation indicate hybrid format.
        if (OldPath <> string.Empty) and (NewPath <> string.Empty) then
        begin
          if Copy(OldPath, 1, 2) = 'a/' then
            Delete(OldPath, 1, 2);

          if Copy(NewPath, 1, 2) = 'b/' then
            Delete(NewPath, 1, 2);

          if SameText(OldPath, NewPath) then
            AIsHybridPatch := True;
        end;
        Exit(APath <> string.Empty);
      end;

      // Accept unified diff file headers inside a Codex patch.
      if (OldPath <> string.Empty) and (NewPath <> string.Empty) then
      begin
        if Copy(OldPath, 1, 2) = 'a/' then
          Delete(OldPath, 1, 2);

        if Copy(NewPath, 1, 2) = 'b/' then
          Delete(NewPath, 1, 2);

        if not SameText(OldPath, NewPath) then
          Exit;

        APath := NewPath;
        AOperation := 'update';
        AIsHybridPatch := True;
        Result := APath <> string.Empty;
      end;
    finally
      TempLines.Free;
    end;
  end;

  function ApplyCodexPatch(out AError: string): boolean;
  var
    LI: integer = 0;
    K: integer = 0;
    SearchFrom: integer = 0;
    FoundIndex: integer = 0;
    AnchorIndex: integer = 0;
    Anchor: string = '';
    LineText: string = '';
    HeaderPath: string = '';
    MoveToHeaderPath: string = '';
    HasBegin: boolean = False;
    HasEnd: boolean = False;
    HasUpdate: boolean = False;
    HasAdd: boolean = False;
    HasDelete: boolean = False;
    HasMoveTo: boolean = False;
    InHunk: boolean = False;

    function ApplyHunk: boolean;
    var
      LI: integer = 0;
      LJ: integer = 0;
      SearchIndex: integer = 0;
      MatchFound: boolean = False;
    begin
      Result := True;
      if not InHunk then
        Exit;

      SearchIndex := SearchFrom;

      // Resolve the optional context anchor from the @@ header.
      if Anchor <> '' then
      begin
        AnchorIndex := -1;
        for LI := SearchFrom to NewLines.Count - 1 do
        begin
          if Pos(Anchor, NewLines[LI]) > 0 then
          begin
            AnchorIndex := LI;
            Break;
          end;
        end;

        if AnchorIndex < 0 then
        begin
          AError := 'patch context anchor not found: ' + Anchor;
          Exit(False);
        end;

        SearchIndex := AnchorIndex + 1;
      end;

      FoundIndex := -1;

      if OldBlock.Count = 0 then
      begin
        if SearchIndex <= NewLines.Count then
          FoundIndex := SearchIndex;
      end
      else
      begin
        for LI := SearchIndex to NewLines.Count - OldBlock.Count do
        begin
          MatchFound := True;
          for LJ := 0 to OldBlock.Count - 1 do
          begin
            if NewLines[LI + LJ] <> OldBlock[LJ] then
            begin
              MatchFound := False;
              Break;
            end;
          end;
          if MatchFound then
          begin
            FoundIndex := LI;
            Break;
          end;
        end;
      end;

      if FoundIndex < 0 then
      begin
        AError := 'patch context does not match file';
        Exit(False);
      end;

      for LI := OldBlock.Count - 1 downto 0 do
        NewLines.Delete(FoundIndex + LI);

      for LI := 0 to NewBlock.Count - 1 do
        NewLines.Insert(FoundIndex + LI, NewBlock[LI]);

      SearchFrom := FoundIndex + NewBlock.Count;
      Inc(HunkCount);
      OldBlock.Clear;
      NewBlock.Clear;
      InHunk := False;
    end;

  begin
    Result := False;
    AError := '';
    LI := 0;

    while LI < PatchLines.Count do
    begin
      LineText := PatchLines[LI];

      // Skip separator blanks only outside a hunk.
      if (not InHunk) and (Trim(LineText) = '') then
      begin
        Inc(LI);
        Continue;
      end;

      if Trim(LineText) = '*** Begin Patch' then
      begin
        if HasBegin then
        begin
          AError := 'duplicate Begin Patch marker';
          Exit;
        end;
        HasBegin := True;
        Inc(LI);
        Continue;
      end;

      if not HasBegin then
      begin
        AError := 'missing Begin Patch marker';
        Exit;
      end;

      if Copy(LineText, 1, Length('*** Add File: ')) = '*** Add File: ' then
      begin
        if HasUpdate or HasAdd or HasDelete then
        begin
          AError := 'only one file operation is supported';
          Exit;
        end;

        HeaderPath := Trim(Copy(LineText, Length('*** Add File: ') + 1, MaxInt));
        PatchPath := StringReplace(NormalizeToolPath(HeaderPath), '\', '/', [rfReplaceAll]);
        ExpectedPath := StringReplace(NormalizeToolPath(RelPath), '\', '/', [rfReplaceAll]);

        if not SameText(PatchPath, ExpectedPath) then
        begin
          AError := 'Add File path does not match the path argument';
          Exit;
        end;

        HasAdd := True;
        Inc(LI);
        Continue;
      end;

      if Copy(LineText, 1, Length('*** Delete File: ')) = '*** Delete File: ' then
      begin
        if HasUpdate or HasAdd or HasDelete then
        begin
          AError := 'only one file operation is supported';
          Exit;
        end;

        HeaderPath := Trim(Copy(LineText, Length('*** Delete File: ') + 1, MaxInt));
        PatchPath := StringReplace(NormalizeToolPath(HeaderPath), '\', '/', [rfReplaceAll]);
        ExpectedPath := StringReplace(NormalizeToolPath(RelPath), '\', '/', [rfReplaceAll]);

        if not SameText(PatchPath, ExpectedPath) then
        begin
          AError := 'Delete File path does not match the path argument';
          Exit;
        end;

        HasDelete := True;
        Inc(LI);
        Continue;
      end;

      if Copy(LineText, 1, Length('*** Update File: ')) = '*** Update File: ' then
      begin
        if HasUpdate or HasAdd or HasDelete then
        begin
          AError := 'only one file operation is supported';
          Exit;
        end;

        HeaderPath := Trim(Copy(LineText, Length('*** Update File: ') + 1, MaxInt));
        PatchPath := StringReplace(NormalizeToolPath(HeaderPath), '\', '/', [rfReplaceAll]);
        ExpectedPath := StringReplace(NormalizeToolPath(RelPath), '\', '/', [rfReplaceAll]);

        if not SameText(PatchPath, ExpectedPath) then
        begin
          AError := 'Update File path does not match the path argument';
          Exit;
        end;

        HasUpdate := True;
        Inc(LI);
        Continue;
      end;

      if Copy(LineText, 1, Length('*** Move to: ')) = '*** Move to: ' then
      begin
        if not HasUpdate then
        begin
          AError := 'Move to requires Update File section';
          Exit;
        end;

        if HasMoveTo then
        begin
          AError := 'duplicate Move to marker';
          Exit;
        end;

        // Re-extract the destination and verify agreement with the header.
        MoveToHeaderPath := StringReplace(NormalizeToolPath(Trim(Copy(LineText, Length('*** Move to: ') + 1, MaxInt))),
          '\', '/', [rfReplaceAll]);

        if (PatchMovePath = '') or (not SameText(MoveToHeaderPath, StringReplace(
          NormalizeToolPath(PatchMovePath), '\', '/', [rfReplaceAll]))) then
        begin
          AError := 'Move to marker is inconsistent with the patch header';
          Exit;
        end;

        HasMoveTo := True;
        Inc(LI);
        Continue;
      end;

      if Trim(LineText) = '*** End Patch' then
      begin
        if not ApplyHunk then
          Exit;
        HasEnd := True;
        Inc(LI);
        Break;
      end;

      if Trim(LineText) = '*** End of File' then
      begin
        if HasAdd or HasDelete then
        begin
          AError := 'End of File marker is not valid for this operation';
          Exit;
        end;

        if not ApplyHunk then
          Exit;

        if SearchFrom <> NewLines.Count then
        begin
          AError := 'End of File marker does not match file position';
          Exit;
        end;

        Inc(LI);
        Continue;
      end;

      if HasDelete then
      begin
        AError := 'Delete File must not contain patch content';
        Exit;
      end;

      if HasAdd then
      begin
        if InHunk then
        begin
          AError := 'invalid Add File content line at patch line ' + IntToStr(LI + 1);
          Exit;
        end;

        // Reject unknown '*** ' markers so typos do not leak into content.
        if (Length(LineText) >= 4) and (Copy(LineText, 1, 4) = '*** ') then
        begin
          AError := 'unknown marker at patch line ' + IntToStr(LI + 1) + ': ' + Copy(LineText, 1, 40);
          Exit;
        end;

        // Add File content is always additive; strip an optional '+' prefix.
        if (Length(LineText) > 0) and (LineText[1] = '+') then
          NewLines.Add(Copy(LineText, 2, MaxInt))
        else
          NewLines.Add(LineText);
        Inc(LI);
        Continue;
      end;

      if Copy(LineText, 1, 2) = '@@' then
      begin
        if not ApplyHunk then
          Exit;
        Anchor := Trim(Copy(LineText, 3, MaxInt));
        InHunk := True;
        Inc(LI);
        Continue;
      end;

      if not InHunk then
      begin
        AError := 'unexpected line outside a patch hunk';
        Exit;
      end;

      if Length(LineText) = 0 then
      begin
        AError := 'invalid patch line prefix';
        Exit;
      end;

      case LineText[1] of
        ' ':
        begin
          OldBlock.Add(Copy(LineText, 2, MaxInt));
          NewBlock.Add(Copy(LineText, 2, MaxInt));
        end;
        '-':
          OldBlock.Add(Copy(LineText, 2, MaxInt));
        '+':
          NewBlock.Add(Copy(LineText, 2, MaxInt));
        else
        begin
          AError := 'invalid patch line prefix';
          Exit;
        end;
      end;

      Inc(LI);
    end;

    if not HasEnd then
    begin
      AError := 'missing End Patch marker';
      Exit;
    end;

    if not (HasUpdate or HasAdd or HasDelete) then
    begin
      AError := 'missing file operation';
      Exit;
    end;

    // Reject unexpected trailing content after End Patch.
    for K := LI to PatchLines.Count - 1 do
    begin
      if Trim(PatchLines[K]) <> '' then
      begin
        AError := 'unexpected content after End Patch';
        Exit;
      end;
    end;

    // Update requires hunks unless a pure Move is requested.
    if HasUpdate and (HunkCount = 0) and not HasMoveTo then
    begin
      AError := 'no patch hunks found';
      Exit;
    end;

    Result := True;
  end;

  function ApplyUnifiedDiff(out AError: string): boolean;
  var
    LI: integer = 0;
    LJ: integer = 0;
    LocalOffset: integer = 0;
    LocalOldStart: integer = 0;
    LocalOldCount: integer = 0;
    LocalNewCount: integer = 0;
    LocalOldIndex: integer = 0;
    PrevPrefix: char = ' ';
    HunkNoNewline: boolean = False;
  begin
    Result := False;
    AError := '';
    LocalOffset := 0;
    HunkCount := 0;

    Regex.Expression := '^@@ -([0-9]+)(,([0-9]+))? \+([0-9]+)(,([0-9]+))? @@(.*)$';
    LI := 0;

    while LI < PatchLines.Count do
    begin
      PatchLine := PatchLines[LI];

      // Skip file headers and git extended headers.
      if (Trim(PatchLine) = '*** Begin Patch') or (Trim(PatchLine) = '*** End Patch') or
        (Copy(PatchLine, 1, Length('*** Update File: ')) = '*** Update File: ') or
        (Copy(PatchLine, 1, Length('*** Add File: ')) = '*** Add File: ') or
        (Copy(PatchLine, 1, Length('*** Delete File: ')) = '*** Delete File: ') or
        (Copy(PatchLine, 1, Length('*** Move to: ')) = '*** Move to: ') or (Copy(PatchLine, 1, 4) = '--- ') or
        (Copy(PatchLine, 1, 4) = '+++ ') or (Copy(PatchLine, 1, 11) = 'diff --git ') or (Copy(PatchLine, 1, 6) = 'index ') or
        (Copy(PatchLine, 1, 15) = 'new file mode ') or (Copy(PatchLine, 1, 19) = 'deleted file mode ') or
        (Copy(PatchLine, 1, 16) = 'similarity index ') or (Copy(PatchLine, 1, 9) = 'old mode ') or
        (Copy(PatchLine, 1, 9) = 'new mode ') or (Copy(PatchLine, 1, 10) = 'rename from ') or
        (Copy(PatchLine, 1, 8) = 'rename to ') or (Copy(PatchLine, 1, 8) = 'copy from ') or
        (Copy(PatchLine, 1, 6) = 'copy to ') then
      begin
        Inc(LI);
        Continue;
      end;

      if not Regex.Exec(PatchLine) then
      begin
        if Trim(PatchLine) = '' then
        begin
          Inc(LI);
          Continue;
        end;
        AError := 'invalid unified diff header at line ' + IntToStr(LI + 1);
        Exit;
      end;

      LocalOldStart := StrToIntDef(Regex.Match[1], -1);
      LocalOldCount := StrToIntDef(Regex.Match[3], 1);
      LocalNewCount := StrToIntDef(Regex.Match[6], 1);

      if (LocalOldStart < 0) or (LocalOldCount < 0) or (LocalNewCount < 0) then
      begin
        AError := 'invalid unified diff line numbers';
        Exit;
      end;

      Inc(LI);
      OldBlock.Clear;
      NewBlock.Clear;
      PrevPrefix := ' ';
      HunkNoNewline := False;

      while LI < PatchLines.Count do
      begin
        PatchLine := PatchLines[LI];

        if Regex.Exec(PatchLine) then
          Break;

        if PatchLine = '\ No newline at end of file' then
        begin
          // The marker must follow the final line of the hunk.
          if (LI + 1 < PatchLines.Count) and (Length(PatchLines[LI + 1]) > 0) and
            (PatchLines[LI + 1][1] in [' ', '+', '-']) then
          begin
            AError := 'newline marker must follow the final hunk line';
            Exit;
          end;

          if PrevPrefix in ['+', ' '] then
            HunkNoNewline := True;
          Inc(LI);
          Continue;
        end;

        if (Length(PatchLine) = 0) or not (PatchLine[1] in [' ', '+', '-']) then
          Break;

        PrevPrefix := PatchLine[1];

        case PatchLine[1] of
          ' ':
          begin
            OldBlock.Add(Copy(PatchLine, 2, MaxInt));
            NewBlock.Add(Copy(PatchLine, 2, MaxInt));
          end;
          '-':
            OldBlock.Add(Copy(PatchLine, 2, MaxInt));
          '+':
            NewBlock.Add(Copy(PatchLine, 2, MaxInt));
          else
            ;
        end;

        Inc(LI);
      end;

      if (OldBlock.Count <> LocalOldCount) or (NewBlock.Count <> LocalNewCount) then
      begin
        AError := 'unified diff hunk line counts do not match header';
        Exit;
      end;

      if LocalOldCount = 0 then
      begin
        // Insertion: LocalOldStart is the line after which to insert (0 = start).
        LocalOldIndex := LocalOldStart + LocalOffset;
        if LocalOldIndex < 0 then
          LocalOldIndex := 0;
        if LocalOldIndex > NewLines.Count then
        begin
          AError := 'hunk position is outside the file range';
          Exit;
        end;
      end
      else
      begin
        LocalOldIndex := LocalOldStart - 1 + LocalOffset;
        if (LocalOldIndex < 0) or (LocalOldIndex + LocalOldCount > NewLines.Count) then
        begin
          AError := 'hunk position is outside the file range';
          Exit;
        end;
      end;

      for LJ := 0 to OldBlock.Count - 1 do
      begin
        if NewLines[LocalOldIndex + LJ] <> OldBlock[LJ] then
        begin
          AError := 'patch context does not match file at hunk ' + IntToStr(HunkCount + 1);
          Exit;
        end;
      end;

      for LJ := LocalOldCount - 1 downto 0 do
        NewLines.Delete(LocalOldIndex + LJ);

      for LJ := 0 to NewBlock.Count - 1 do
        NewLines.Insert(LocalOldIndex + LJ, NewBlock[LJ]);

      // Update the trailing-newline state only when this hunk reaches EOF.
      if LocalOldIndex + LocalNewCount = NewLines.Count then
        ResultNoNewlineAtEOF := HunkNoNewline;

      LocalOffset := LocalOffset + LocalNewCount - LocalOldCount;
      Inc(HunkCount);
    end;

    if HunkCount = 0 then
    begin
      AError := 'no unified diff hunks found';
      Exit;
    end;

    Result := True;
  end;

begin
  FPreview := string.Empty;
  Result := '{"error": "invalid arguments"}';
  if AArgs = nil then
    Exit;

  RelPath := AArgs.Get('path', '');
  Patch := AArgs.Get('patch', '');

  // Accept the common input alias used by some models
  if Patch = string.Empty then
  begin
    Patch := AArgs.Get('input', string.Empty);

    if Patch <> string.Empty then
      if Assigned(FOnLog) then
        FOnLog('ApplyPatch: accepted "input" alias instead of "patch"', 'tool');
  end;

  if Patch = string.Empty then
  begin
    Result := '{"error": "patch is required"}';
    Exit;
  end;

  if Length(Patch) > MAX_WRITE_BYTES then
  begin
    Result := '{"error": "patch too large"}';
    Exit;
  end;

  // Resolve the target path, operation and optional Move destination.
  if not ExtractCodexPatchPath(Patch, PatchPath, IsCodexPatch, IsHybridPatch, PatchOperation, PatchMovePath) then
  begin
    Result := '{"error": "invalid or missing file operation path"}';
    Exit;
  end;

  if RelPath = string.Empty then
  begin
    if not IsCodexPatch then
    begin
      Result := '{"error": "path is required for unified diff"}';
      Exit;
    end;

    RelPath := PatchPath;
  end;

  FullPath := SafePath(RelPath);
  if FullPath = '' then
  begin
    Result := SafePathError;
    Exit;
  end;

  if DirectoryExists(FullPath) then
  begin
    Result := '{"error": "path is a directory"}';
    Exit;
  end;

  // Validate the Move destination when present.
  HasMove := False;
  IsPureMove := False;
  if PatchMovePath <> '' then
  begin
    if PatchOperation <> 'update' then
    begin
      Result := '{"error": "Move to requires Update File"}';
      Exit;
    end;

    MovePathFull := SafePath(PatchMovePath);
    if MovePathFull = '' then
    begin
      Result := SafePathError;
      Exit;
    end;

    if SamePath(MovePathFull, FullPath) then
    begin
      Result := '{"error": "move destination must differ from source"}';
      Exit;
    end;

    if DirectoryExists(MovePathFull) then
    begin
      Result := '{"error": "move destination is a directory"}';
      Exit;
    end;

    if FileExists(MovePathFull) then
    begin
      Result := '{"error": "move destination already exists"}';
      Exit;
    end;

    HasMove := True;

    // Detect pure Move (no hunks) to allow binary source files.
    TmpText := NormalizeLineBreaks(Patch, #10);
    IsPureMove := Pos(#10'@@', #10 + TmpText) = 0;
  end;

  // Validate the target file according to the requested operation.
  if PatchOperation = 'add' then
  begin
    if FileExists(FullPath) then
    begin
      Result := '{"error": "file already exists"}';
      Exit;
    end;
  end
  else
  begin
    if not FileExists(FullPath) then
    begin
      Result := BuildFileNotFoundError(FullPath, RelPath);
      Exit;
    end;

    if (PatchOperation <> 'delete') and (not IsPureMove) and TOS.IsBinaryFile(FullPath) then
    begin
      Result := '{"error": "binary file detected, cannot edit binary files"}';
      Exit;
    end;
  end;

  // Delete File does not require reading or parsing file contents.
  if PatchOperation = 'delete' then
  begin
    if not IsCodexPatch then
    begin
      Result := '{"error": "Delete File requires a Codex patch"}';
      Exit;
    end;

    if not ReadTextFileSafe(FullPath, FileContent) then
    begin
      Result := '{"error": "cannot read file"}';
      Exit;
    end;

    Lines := TStringList.Create;
    PatchLines := TStringList.Create;
    NewLines := TStringList.Create;
    OldBlock := TStringList.Create;
    NewBlock := TStringList.Create;
    Regex := TRegExpr.Create;
    try
      Lines.Text := NormalizeLineBreaks(FileContent, #10);
      NewLines.Assign(Lines);

      PatchLines.Text := NormalizeLineBreaks(Patch, #10);
      if not ApplyCodexPatch(ErrorMsg) then
      begin
        Result := '{"error": ' + JSONQuote(ErrorMsg) + '}';
        Exit;
      end;

      NewLines.Clear;
      BuildPatchPreview(Lines, NewLines, False);

      if not DeleteFile(FullPath) then
      begin
        FPreview := string.Empty;
        Result := '{"error": "delete failed, file may be locked"}';
        Exit;
      end;

      Result := '{"ok": true, "deleted": true}';
    finally
      Regex.Free;
      NewBlock.Free;
      OldBlock.Free;
      NewLines.Free;
      PatchLines.Free;
      Lines.Free;
    end;
    Exit;
  end;

  // Read the source only when its content will actually be modified.
  if (PatchOperation = 'update') and not IsPureMove then
  begin
    if not ReadTextFileSafe(FullPath, FileContent) then
    begin
      Result := '{"error": "cannot read file"}';
      Exit;
    end;

    OrigLineBreak := DetectLineBreak(FileContent);
    NoNewlineAtEOF := not HasTrailingNewline(FileContent);
  end
  else
  begin
    FileContent := string.Empty;
    OrigLineBreak := #10;
    NoNewlineAtEOF := False;
  end;

  Lines := TStringList.Create;
  PatchLines := TStringList.Create;
  NewLines := TStringList.Create;
  OldBlock := TStringList.Create;
  NewBlock := TStringList.Create;
  Regex := TRegExpr.Create;
  try
    TmpText := NormalizeLineBreaks(Patch, #10);
    PatchLines.Text := TmpText;

    TmpText := NormalizeLineBreaks(FileContent, #10);
    Lines.Text := TmpText;

    NewLines.Assign(Lines);

    // Detect the patch format by its opening marker.
    IsCodexPatch := False;
    for I := 0 to PatchLines.Count - 1 do
    begin
      if Trim(PatchLines[I]) = '' then
        Continue;
      IsCodexPatch := Trim(PatchLines[I]) = '*** Begin Patch';
      Break;
    end;

    HunkCount := 0;
    ResultNoNewlineAtEOF := NoNewlineAtEOF;

    if IsCodexPatch and not IsHybridPatch then
    begin
      if not ApplyCodexPatch(ErrorMsg) then
      begin
        Result := '{"error": ' + JSONQuote(ErrorMsg) + '}';
        Exit;
      end;
    end
    else
    begin
      if not ApplyUnifiedDiff(ErrorMsg) then
      begin
        Result := '{"error": ' + JSONQuote(ErrorMsg) + '}';
        Exit;
      end;
    end;

    TmpText := NewLines.Text;

    if ResultNoNewlineAtEOF then
      TmpText := StripTrailingNewline(TmpText);

    // Restore the original line break style.
    TmpText := NormalizeLineBreaks(TmpText, OrigLineBreak);

    if Length(TmpText) > MAX_WRITE_BYTES then
    begin
      Result := '{"error": "resulting file is too large"}';
      Exit;
    end;

    // Build the preview before writing the resulting content.
    if not IsPureMove then
      BuildPatchPreview(Lines, NewLines, PatchOperation <> 'add');

    // Recheck the target before creating a new file.
    if (PatchOperation = 'add') and FileExists(FullPath) then
    begin
      Result := '{"error": "file already exists"}';
      Exit;
    end;

    if PatchOperation = 'add' then
    begin
      if not ForceDirectories(ExtractFileDir(FullPath)) then
      begin
        Result := '{"error": "cannot create parent directory"}';
        Exit;
      end;
    end;

    // Handle Move to destination.
    if HasMove then
    begin
      if not ForceDirectories(ExtractFileDir(MovePathFull)) then
      begin
        Result := '{"error": "cannot create move destination directory"}';
        Exit;
      end;

      if FileExists(MovePathFull) then
      begin
        Result := '{"error": "move destination already exists"}';
        Exit;
      end;

      // Pure Move: rename without rewriting file content.
      if IsPureMove then
      begin
        if not RenameFile(FullPath, MovePathFull) then
        begin
          Result := '{"error": "cannot move file"}';
          Exit;
        end;

        Result := '{"ok": true, "moved": true, "hunks_applied": 0}';
        Exit;
      end;

      // Move with content update: write destination, then remove source.
      if not WriteTextFileSafe(MovePathFull, TmpText) then
      begin
        FPreview := string.Empty;
        Result := '{"error": "cannot write move destination"}';
        Exit;
      end;

      if not DeleteFile(FullPath) then
      begin
        // Roll back the destination on failed source deletion.
        if DeleteFile(MovePathFull) then
          Result := '{"error": "cannot delete source after move; destination rolled back"}'
        else
          Result := '{"error": "cannot delete source after move; both files remain"}';
        FPreview := string.Empty;
        Exit;
      end;

      Result := '{"ok": true, "moved": true, "hunks_applied": ' + IntToStr(HunkCount) + '}';
      Exit;
    end;

    if not WriteTextFileSafe(FullPath, TmpText) then
    begin
      FPreview := string.Empty;
      Result := '{"error": "cannot write file"}';
      Exit;
    end;

    if PatchOperation = 'add' then
      Result := '{"ok": true, "added": true}'
    else
      Result := '{"ok": true, "hunks_applied": ' + IntToStr(HunkCount) + '}';
  finally
    Regex.Free;
    NewBlock.Free;
    OldBlock.Free;
    NewLines.Free;
    PatchLines.Free;
    Lines.Free;
  end;
end;

function TAgentToolRuntime.DoDeleteFile(AArgs: TJSONObject): string;
var
  RelPath, FullPath: string;
begin
  Result := '{"error": "invalid arguments"}';
  if AArgs = nil then
    Exit;
  RelPath := AArgs.Get('path', '');
  FullPath := SafePath(RelPath);
  if FullPath = '' then
  begin
    Result := SafePathError;
    Exit;
  end;
  if not FileExists(FullPath) then
  begin
    Result := '{"error": ' + ('file not found: ' + RelPath).ToJSON + '}';
    Exit;
  end;
  try
    if DeleteFile(FullPath) then
      Result := '{"ok": true}'
    else
      Result := '{"error": "delete failed, file may be locked"}';
  except
    on E: Exception do
      Result := '{"error": "' + StringReplace(E.Message, '"', '\"', [rfReplaceAll]) + '"}';
  end;
end;

function TAgentToolRuntime.DoMoveFile(AArgs: TJSONObject): string;
var
  SrcRel, DstRel, SrcFull, DstFull: string;
begin
  Result := '{"error": "invalid arguments"}';
  if AArgs = nil then
    Exit;
  SrcRel := AArgs.Get('source', '');
  DstRel := AArgs.Get('destination', '');
  SrcFull := SafePath(SrcRel);
  DstFull := SafePath(DstRel);
  if (SrcFull = '') or (DstFull = '') then
  begin
    Result := SafePathError;
    Exit;
  end;
  if not FileExists(SrcFull) then
  begin
    Result := '{"error": ' + ('source not found: ' + SrcRel).ToJSON + '}';
    Exit;
  end;
  if FileExists(DstFull) then
  begin
    Result := '{"error": "destination already exists, delete it first or choose another name"}';
    Exit;
  end;
  ForceDirectories(ExtractFileDir(DstFull));
  try
    if RenameFile(SrcFull, DstFull) then
      Result := '{"ok": true}'
    else
      Result := '{"error": "move failed"}';
  except
    on E: Exception do
      Result := '{"error": "' + StringReplace(E.Message, '"', '\"', [rfReplaceAll]) + '"}';
  end;
end;

function TAgentToolRuntime.DoCopyFile(AArgs: TJSONObject): string;
var
  SrcRel, DstRel, SrcFull, DstFull: string;
  Stream: TFileStream;
  Size: int64;
begin
  Result := '{"error": "invalid arguments"}';
  if AArgs = nil then
    Exit;
  SrcRel := AArgs.Get('source', '');
  DstRel := AArgs.Get('destination', '');
  SrcFull := SafePath(SrcRel);
  DstFull := SafePath(DstRel);
  if (SrcFull = '') or (DstFull = '') then
  begin
    Result := SafePathError;
    Exit;
  end;
  if not FileExists(SrcFull) then
  begin
    Result := '{"error": ' + ('source not found: ' + SrcRel).ToJSON + '}';
    Exit;
  end;
  ForceDirectories(ExtractFileDir(DstFull));
  try
    Stream := TFileStream.Create(SrcFull, fmOpenRead or fmShareDenyNone);
    try
      Size := Stream.Size;
    finally
      Stream.Free;
    end;
    if CopyFile(SrcFull, DstFull, False) then
      Result := '{"ok": true, "bytes": ' + IntToStr(Size) + '}'
    else
      Result := '{"error": "copy failed"}';
  except
    on E: Exception do
      Result := '{"error": "' + StringReplace(E.Message, '"', '\"', [rfReplaceAll]) + '"}';
  end;
end;

function TAgentToolRuntime.DoFileInfo(AArgs: TJSONObject): string;
var
  RelPath, FullPath, LineCountJson: string;
  IsDir, IsText, PreviousWasCR: boolean;
  Size, LineCount: int64;
  MTime: TDateTime;
  Info: TSearchRec;
  Res, BytesRead, I: integer;
  Buffer: array of byte = nil;
  Stream: TFileStream;
  LastByte: byte;
begin
  Result := '{"error": "invalid arguments"}';
  if AArgs = nil then
    Exit;
  RelPath := AArgs.Get('path', '');
  FullPath := SafePath(RelPath);
  if FullPath = '' then
  begin
    Result := SafePathError;
    Exit;
  end;
  Res := FindFirst(FullPath, faAnyFile, Info);
  if Res <> 0 then
  begin
    Result := BuildFileNotFoundError(FullPath, RelPath);
    Exit;
  end;
  try
    IsDir := (Info.Attr and faDirectory) <> 0;
    Size := Info.Size;
    MTime := FileDateToDateTime(Info.Time);
  finally
    FindClose(Info);
  end;

  LineCountJson := string.Empty;
  if not IsDir then
  begin
    IsText := True;
    LineCount := 0;
    PreviousWasCR := False;
    LastByte := 0;

    // Read the file in blocks to count text lines
    SetLength(Buffer, 65536);
    Stream := TFileStream.Create(FullPath, fmOpenRead or fmShareDenyNone);
    try
      repeat
        BytesRead := Stream.Read(Buffer[0], Length(Buffer));

        for I := 0 to BytesRead - 1 do
        begin
          LastByte := Buffer[I];

          if LastByte = 0 then
          begin
            IsText := False;
            Break;
          end;

          if LastByte = 13 then
          begin
            Inc(LineCount);
            PreviousWasCR := True;
          end
          else if LastByte = 10 then
          begin
            if not PreviousWasCR then
              Inc(LineCount);
            PreviousWasCR := False;
          end
          else
            PreviousWasCR := False;
        end;

        if not IsText then
          Break;
      until BytesRead = 0;
    finally
      Stream.Free;
    end;

    if IsText then
    begin
      // Count the final line when it has no trailing line break
      if (Size > 0) and not (LastByte in [10, 13]) then
        Inc(LineCount);

      AddPreviewLine('f', 0, Format(rsToolSize, [IntToStr(Size)]));
      AddPreviewLine('f', 0, Format(rsToolLineCount, [IntToStr(LineCount)]));
      LineCountJson := ', "line_count": ' + IntToStr(LineCount);
    end;
  end;

  // Build a compact property preview
  if IsDir then
    AddPreviewLine('f', 0, rsToolTypeDirectory)
  else
    AddPreviewLine('f', 0, rsToolTypeFile);

  if IsDir or not IsText then
    AddPreviewLine('f', 0, Format(rsToolSize, [IntToStr(Size)]));

  AddPreviewLine('f', 0, Format(rsToolModified, [FormatDateTime('yyyy-mm-dd hh:nn:ss', MTime)]));

  Result := '{"exists": true, "is_directory": ' + BoolToStr(IsDir, 'true', 'false') + ', "size": ' +
    IntToStr(Size) + LineCountJson + ', "modified": "' + FormatDateTime('yyyy-mm-dd hh:nn:ss', MTime) + '"}';
end;

function TAgentToolRuntime.DoCreateDirectory(AArgs: TJSONObject): string;
const
  MAX_PATH_LENGTH = 1024;
  MAX_DIRECTORY_DEPTH = 32;
var
  RelPath, FullPath, CheckPath: string;
  I, Depth: integer;
begin
  Result := '{"error": "invalid arguments"}';
  if AArgs = nil then
    Exit;

  RelPath := Trim(AArgs.Get('path', string.Empty));
  if RelPath = string.Empty then
  begin
    Result := '{"error": "directory path is required"}';
    Exit;
  end;

  if Length(RelPath) > MAX_PATH_LENGTH then
  begin
    Result := '{"error": "directory path is too long (maximum 1024 characters)"}';
    Exit;
  end;

  // Limit directory nesting to prevent excessive recursive creation
  CheckPath := StringReplace(RelPath, '\', '/', [rfReplaceAll]);
  Depth := 0;

  for I := 1 to Length(CheckPath) do
    if (CheckPath[I] <> '/') and ((I = 1) or (CheckPath[I - 1] = '/')) then
      Inc(Depth);

  if Depth > MAX_DIRECTORY_DEPTH then
  begin
    Result := '{"error": "directory nesting limit exceeded (maximum 32 levels)"}';
    Exit;
  end;

  FullPath := SafePath(RelPath);
  if FullPath = string.Empty then
  begin
    Result := SafePathError;
    Exit;
  end;

  if FileExists(FullPath) then
  begin
    Result := '{"error": ' + ('a file already exists at the requested path: ' + RelPath).ToJSON + '}';
    Exit;
  end;

  if DirectoryExists(FullPath) then
  begin
    Result := '{"ok": true, "already_existed": true}';
    Exit;
  end;

  try
    if not ForceDirectories(FullPath) then
    begin
      Result := '{"error": ' + ('cannot create directory: ' + RelPath).ToJSON + '}';
      Exit;
    end;

    if not DirectoryExists(FullPath) then
    begin
      Result := '{"error": ' + ('directory was not created: ' + RelPath).ToJSON + '}';
      Exit;
    end;

    Result := '{"ok": true}';
  except
    on E: Exception do
      Result := '{"error": ' + (E.Message + ' (' + RelPath + ')').ToJSON + '}';
  end;
end;

function TAgentToolRuntime.DoGlob(AArgs: TJSONObject): string;
const
  MAX_RESULTS = 2000;
  MAX_TOTAL_BYTES = 50000;
var
  RelPath, FullPath, Pattern, BaseRoot, RelativePath: string;
  Recursive, PatternHasPath, Truncated: boolean;
  Files, Patterns, Matches: TStringList;
  Arr: TJSONArray;
  I, J, P, TotalBytes: integer;
  Regex: TRegExpr;

  function EscapeRegexChar(const AChar: char): string;
  begin
    if AChar in ['\', '.', '+', '(', ')', '^', '$', '|', '{', '}', ']'] then
      Result := '\' + AChar
    else
      Result := AChar;
  end;

  // Converts a glob pattern into an anchored regular expression
  function GlobToRegex(const APattern: string): string;
  var
    K, ClassEnd, ClassIndex: integer;
    C: char;
    ClassContent, ClassChar: string;
  begin
    Result := '^';
    K := 1;

    while K <= Length(APattern) do
    begin
      C := APattern[K];

      case C of
        '*':
        begin
          if (K < Length(APattern)) and (APattern[K + 1] = '*') then
          begin
            Inc(K, 2);

            // **/ matches zero or more directory levels
            if (K <= Length(APattern)) and (APattern[K] = '/') then
            begin
              Result := Result + '(.*/)?';
              Inc(K);
            end
            else
              Result := Result + '.*';
          end
          else
          begin
            Result := Result + '[^/]*';
            Inc(K);
          end;
        end;

        '?':
        begin
          // Match exactly one character except a path separator
          Result := Result + '[^/]';
          Inc(K);
        end;

        '[':
        begin
          ClassEnd := K + 1;

          while (ClassEnd <= Length(APattern)) and (APattern[ClassEnd] <> ']') do
            Inc(ClassEnd);

          if (ClassEnd > Length(APattern)) or (ClassEnd = K + 1) then
          begin
            Result := Result + '\[';
            Inc(K);
          end
          else
          begin
            ClassContent := Copy(APattern, K + 1, ClassEnd - K - 1);

            // Support [!abc] negated character classes
            if ClassContent[1] = '!' then
              ClassContent[1] := '^';

            // Escape special characters inside character classes
            Result := Result + '[';

            for ClassIndex := 1 to Length(ClassContent) do
            begin
              ClassChar := ClassContent[ClassIndex];

              if ClassChar = '\' then
                Result := Result + '\\'
              else if (ClassChar = '^') and (ClassIndex = 1) then
                Result := Result + '\^'
              else if ClassChar = ']' then
                Result := Result + '\]'
              else
                Result := Result + ClassChar;
            end;

            Result := Result + ']';
            K := ClassEnd + 1;
          end;
        end;

        else
        begin
          Result := Result + EscapeRegexChar(C);
          Inc(K);
        end;
      end;
    end;

    Result := Result + '$';
  end;

  // Expands brace alternatives, including multiple and nested expressions
  procedure ExpandPattern(const APattern: string);
  var
    OpenPos, ClosePos, K, Depth, StartPos: integer;
    Prefix, Suffix, Body, Item: string;
  begin
    OpenPos := 0;

    // Find the first opening brace
    for K := 1 to Length(APattern) do
      if APattern[K] = '{' then
      begin
        OpenPos := K;
        Break;
      end;

    if OpenPos = 0 then
    begin
      Patterns.Add(APattern);
      Exit;
    end;

    Depth := 0;
    ClosePos := 0;

    // Find the matching closing brace
    for K := OpenPos to Length(APattern) do
    begin
      if APattern[K] = '{' then
        Inc(Depth)
      else if APattern[K] = '}' then
      begin
        Dec(Depth);
        if Depth = 0 then
        begin
          ClosePos := K;
          Break;
        end;
      end;
    end;

    if ClosePos = 0 then
    begin
      Patterns.Add(APattern);
      Exit;
    end;

    Prefix := Copy(APattern, 1, OpenPos - 1);
    Suffix := Copy(APattern, ClosePos + 1, MaxInt);
    Body := Copy(APattern, OpenPos + 1, ClosePos - OpenPos - 1);

    Depth := 0;
    StartPos := 1;

    // Split alternatives only at the current brace level
    for K := 1 to Length(Body) + 1 do
    begin
      if K <= Length(Body) then
      begin
        if Body[K] = '{' then
          Inc(Depth)
        else if Body[K] = '}' then
          Dec(Depth);
      end;

      if K > Length(Body) then
      begin
        Item := Copy(Body, StartPos, K - StartPos);
        ExpandPattern(Prefix + Item + Suffix);
      end
      else if (Body[K] = ',') and (Depth = 0) then
      begin
        Item := Copy(Body, StartPos, K - StartPos);
        StartPos := K + 1;

        ExpandPattern(Prefix + Item + Suffix);
      end;
    end;
  end;

begin
  Result := '{"error": "invalid arguments"}';

  if AArgs = nil then
    Exit;

  RelPath := AArgs.Get('path', string.Empty);
  Pattern := AArgs.Get('pattern', '*');
  Recursive := GetBoolArg(AArgs, 'recursive', True);

  if Pattern = string.Empty then
    Pattern := '*';

  // Normalize path separators and remove leading current-directory segments
  Pattern := StringReplace(Pattern, '\', '/', [rfReplaceAll]);

  while Copy(Pattern, 1, 2) = './' do
    Delete(Pattern, 1, 2);

  // Double-star patterns always require recursive traversal
  if Pos('**', Pattern) > 0 then
    Recursive := True;

  FullPath := SafePath(RelPath);
  if FullPath = string.Empty then
  begin
    Result := SafePathError;
    Exit;
  end;

  if not DirectoryExists(FullPath) then
  begin
    Result := '{"error": ' + ('directory not found: ' + RelPath).ToJSON + '}';
    Exit;
  end;

  BaseRoot := IncludeTrailingPathDelimiter(GetEffectiveRootPath);

  Files := TStringList.Create;
  Patterns := TStringList.Create;
  Matches := TStringList.Create;
  Arr := TJSONArray.Create;
  Regex := nil;

  try
    Files.Sorted := True;
    Files.Duplicates := dupIgnore;

    Patterns.Sorted := True;
    Patterns.Duplicates := dupIgnore;

    Matches.Sorted := True;
    Matches.Duplicates := dupIgnore;

    ExpandPattern(Pattern);

    // Collect files once; match patterns against their relative paths
    FindAllFiles(Files, FullPath, '*', Recursive);

    Regex := TRegExpr.Create;

    for I := 0 to Patterns.Count - 1 do
    begin
      Regex.Expression := GlobToRegex(Patterns[I]);

      {$IFDEF MSWINDOWS}
      Regex.ModifierI := True;
      {$ENDIF}

      // Patterns without a slash match filenames at any directory depth
      PatternHasPath := Pos('/', Patterns[I]) > 0;

      for J := 0 to Files.Count - 1 do
      begin
        RelativePath := ExtractRelativePath(IncludeTrailingPathDelimiter(FullPath), Files[J]);
        RelativePath := StringReplace(RelativePath, '\', '/', [rfReplaceAll]);

        if not PatternHasPath then
        begin
          P := LastDelimiter('/', RelativePath);
          if P > 0 then
            RelativePath := Copy(RelativePath, P + 1, MaxInt);
        end;

        if Regex.Exec(RelativePath) then
          Matches.Add(Files[J]);

        // Stop once enough unique matches have been collected
        if Matches.Count > MAX_RESULTS then
          Break;
      end;

      if Matches.Count > MAX_RESULTS then
        Break;
    end;

    TotalBytes := 0;
    Truncated := False;

    for I := 0 to Matches.Count - 1 do
    begin
      if Arr.Count >= MAX_RESULTS then
      begin
        Truncated := True;
        Break;
      end;

      if TotalBytes >= MAX_TOTAL_BYTES then
      begin
        Truncated := True;
        Break;
      end;

      RelPath := TOS.RelativeToRoot(BaseRoot, Matches[I]);

      if IsJunkFileForFind(RelPath) then
        Continue;

      Arr.Add(RelPath);
      Inc(TotalBytes, Length(RelPath) + 4);
    end;

    // Build a separate preview from the matched paths
    for I := 0 to Arr.Count - 1 do
      AddPreviewLine('f', 0, Arr.Items[I].AsString);

    Result := '{"count": ' + IntToStr(Arr.Count) + ', "truncated": ' + BoolToStr(Truncated, 'true', 'false') +
      ', "files": ' + Arr.AsJSON + '}';

  finally
    Regex.Free;
    Arr.Free;
    Matches.Free;
    Patterns.Free;
    Files.Free;
  end;
end;

function TAgentToolRuntime.DoGrep(AArgs: TJSONObject): string;
const
  MAX_MATCHES = 500;
  MAX_FILE_SIZE = 1024 * 1024;
  MAX_FILES_SCANNED = 2000;
  // Wall-clock budget for a single grep call to protect the agent loop
  MAX_GREP_MS = 10000;
  // Byte and per-line caps for the total response to the model
  MAX_TOTAL_BYTES = 50000;
  MAX_MATCH_LINE_CHARS = 300;
var
  RelPath, FullPath, Pattern, IncludePattern, Content: string;
  SearchPattern: string;
  Recursive, Literal, LiteralExplicit, AutoRegex, SingleFile, ScanLimited: boolean;
  CaseSensitive: boolean;
  Files: TStringList;
  Matches: TJSONArray;
  I, FilesScanned: integer;
  BaseRoot: string;
  Regex: TRegExpr;
  GitPatterns: TStringList;
  StartTick: QWord;
  TimedOut: boolean;
  TotalBytes: integer;
  MaxResults: integer;

// Returns True for VCS, build output and package caches to skip
  function IsJunkPath(const ARelPath: string): boolean;
  var
    Low: string;
  begin
    Low := '/' + LowerCase(StringReplace(ARelPath, '\\', '/', [rfReplaceAll])) + '/';
    Result := (Pos('/.git/', Low) > 0) or (Pos('/.svn/', Low) > 0) or (Pos('/.hg/', Low) > 0) or
      (Pos('/node_modules/', Low) > 0) or (Pos('/__pycache__/', Low) > 0) or (Pos('/bin/', Low) > 0) or
      (Pos('/obj/', Low) > 0) or (Pos('/.vs/', Low) > 0) or (Pos('/.idea/', Low) > 0) or (Pos('/dist/', Low) > 0) or
      (Pos('/build/', Low) > 0) or (Pos('/target/', Low) > 0);
  end;

  // Scans one file, appending matches to the shared Matches array
  procedure ScanFile(const AFullPath, ARelPath: string);
  var
    Lines: TStringList;
    J: integer;
    Line: string;
    MatchObj: TJSONObject;
    FR: TSearchRec;
    HasMatch: boolean;
  begin
    if Matches.Count >= MaxResults then
      Exit;
    if FindFirst(AFullPath, faAnyFile, FR) = 0 then
    try
      if FR.Size > MAX_FILE_SIZE then
        Exit;
    finally
      FindClose(FR);
    end;

    if TOS.IsBinaryFile(AFullPath) then
      Exit;

    Lines := TStringList.Create;
    try
      if not ReadTextFileSafe(AFullPath, Content) then
        Exit;
      Lines.Text := Content;

      for J := 0 to Lines.Count - 1 do
      begin
        if Matches.Count >= MaxResults then
          Break;
        if TotalBytes >= MAX_TOTAL_BYTES then
          Break;

        Line := Lines[J];

        if Literal then
        begin
          if CaseSensitive then
            HasMatch := Pos(Pattern, Line) > 0
          else
            HasMatch := Pos(SearchPattern, LowerCase(Line)) > 0;
        end
        else
        begin
          try
            HasMatch := Regex.Exec(Line);
          except
            HasMatch := False;
          end;
        end;

        if HasMatch then
        begin
          if Length(Line) > MAX_MATCH_LINE_CHARS then
            Line := Copy(Line, 1, MAX_MATCH_LINE_CHARS) + '... [truncated]';
          MatchObj := TJSONObject.Create;
          MatchObj.Add('file', ARelPath);
          MatchObj.Add('line', J + 1);
          MatchObj.Add('text', Line);
          Matches.Add(MatchObj);
          Inc(TotalBytes, Length(ARelPath) + Length(Line) + 30);
        end;
      end;
    finally
      Lines.Free;
    end;
  end;

begin
  Result := '{"error": "invalid arguments"}';
  if AArgs = nil then
    Exit;

  Pattern := AArgs.Get('pattern', '');
  if Pattern = string.Empty then
    Pattern := AArgs.Get('query', '');

  IncludePattern := Trim(AArgs.Get('include', ''));

  if Pattern = string.Empty then
  begin
    Result := '{"error": "pattern or query required"}';
    Exit;
  end;

  // Configure case sensitivity
  CaseSensitive := GetBoolArg(AArgs, 'case_sensitive', False);
  SearchPattern := Pattern;
  if not CaseSensitive then
    SearchPattern := LowerCase(Pattern);

  // Clamp the requested result limit
  if AArgs.Find('max_results') <> nil then
    MaxResults := AArgs.Get('max_results', MAX_MATCHES)
  else
    MaxResults := AArgs.Get('limit', MAX_MATCHES);

  if MaxResults < 1 then
    MaxResults := 1
  else if MaxResults > MAX_MATCHES then
    MaxResults := MAX_MATCHES;

  RelPath := AArgs.Get('path', '');
  Recursive := GetBoolArg(AArgs, 'recursive', True);

  // Auto-enable regex mode when pattern clearly uses regex syntax
  LiteralExplicit := AArgs.Find('literal') <> nil;
  Literal := GetBoolArg(AArgs, 'literal', True);
  AutoRegex := False;
  if Literal and not LiteralExplicit and PatternLooksLikeRegex(Pattern) then
  begin
    Literal := False;
    AutoRegex := True;
  end;

  FullPath := SafePath(RelPath);
  if FullPath = '' then
  begin
    Result := SafePathError;
    Exit;
  end;

  if not FileExists(FullPath) and not DirectoryExists(FullPath) then
  begin
    Result := '{"error": "path is neither a file nor a directory"}';
    Exit;
  end;

  BaseRoot := IncludeTrailingPathDelimiter(GetEffectiveRootPath);
  Regex := nil;

  if not Literal then
  begin
    Regex := TRegExpr.Create;
    try
      Regex.ModifierI := not CaseSensitive;
      Regex.Expression := Pattern;
      // Trigger compilation on empty string to surface syntax errors early
      Regex.Exec('');
    except
      on E: Exception do
      begin
        Regex.Free;
        Result := '{"error": "invalid regex: ' + E.Message.ToJSON +
          '", "hint": "set literal=true to search for the exact string"}';
        Exit;
      end;
    end;
  end;

  Files := TStringList.Create;
  Matches := TJSONArray.Create;
  GitPatterns := LoadGitignorePatterns(GetEffectiveRootPath);
  ScanLimited := False;
  FilesScanned := 0;
  TimedOut := False;
  TotalBytes := 0;
  StartTick := GetTickCount64;

  try
    // A path to a file searches only that file, like Unix grep file.txt
    SingleFile := FileExists(FullPath) and not DirectoryExists(FullPath);
    if SingleFile then
    begin
      if (IncludePattern = '') or MatchesMask(ExtractFileName(FullPath), IncludePattern) then
      begin
        Inc(FilesScanned);
        ScanFile(FullPath, TOS.RelativeToRoot(BaseRoot, FullPath));
      end;
    end
    else
    begin
      FindAllFiles(Files, FullPath, '*.*', Recursive);
      for I := 0 to Files.Count - 1 do
      begin
        if Matches.Count >= MaxResults then
          Break;
        if TotalBytes >= MAX_TOTAL_BYTES then
        begin
          ScanLimited := True;
          Break;
        end;
        if FilesScanned >= MAX_FILES_SCANNED then
        begin
          ScanLimited := True;
          Break;
        end;
        // Abort the whole scan when the time budget is exhausted
        if GetTickCount64 - StartTick >= MAX_GREP_MS then
        begin
          ScanLimited := True;
          TimedOut := True;
          Break;
        end;
        RelPath := TOS.RelativeToRoot(BaseRoot, Files[I]);
        if IsJunkPath(RelPath) or IsIgnoredByGitignore(RelPath, GitPatterns) then
          Continue;
        if (IncludePattern <> '') and not MatchesMask(ExtractFileName(Files[I]), IncludePattern) then
          Continue;
        Inc(FilesScanned);
        ScanFile(Files[I], RelPath);
      end;
      if (not TimedOut) and (FilesScanned >= MAX_FILES_SCANNED) then
        ScanLimited := True;
    end;

    // Group matching lines by file in the preview
    for I := 0 to Matches.Count - 1 do
    begin
      if (I = 0) or (TJSONObject(Matches.Items[I]).Get('file', '') <> TJSONObject(Matches.Items[I - 1]).Get('file', '')) then
        AddPreviewLine('f', 0, TJSONObject(Matches.Items[I]).Get('file', ''));

      AddPreviewLine('=', TJSONObject(Matches.Items[I]).Get('line', 0),
        TJSONObject(Matches.Items[I]).Get('text', ''));
    end;

    Result := '{"count": ' + IntToStr(Matches.Count) + ', "truncated": ' + BoolToStr(Matches.Count >= MaxResults, 'true', 'false') +
      ', "scanned_files": ' + IntToStr(FilesScanned) + ', "scan_limited": ' + BoolToStr(ScanLimited, 'true', 'false') +
      ', "timed_out": ' + BoolToStr(TimedOut, 'true', 'false');

    if AutoRegex then
      Result := Result + ', "auto_regex": true';

    Result := Result + ', "matches": ' + Matches.AsJSON + '}';
  finally
    Matches.Free;
    Files.Free;
    GitPatterns.Free;
    if Regex <> nil then
      Regex.Free;
  end;
end;

function TAgentToolRuntime.DoExecCommand(AArgs: TJSONObject): string;
const
  MAX_TIMEOUT_SECONDS = 3600;
var
  Command, Shell: string;
  TimeoutSeconds, TimeoutMs: integer;
begin
  Result := '{"error": "invalid arguments"}';
  if AArgs = nil then
    Exit;

  Command := Trim(AArgs.Get('command', string.Empty));
  if Command = string.Empty then
    Command := Trim(AArgs.Get('script', string.Empty));

  if Command = string.Empty then
  begin
    Result := '{"error": "command required"}';
    Exit;
  end;

  Shell := Trim(AArgs.Get('shell', 'native'));

  // Zero keeps the configured application timeout
  TimeoutMs := -1;
  TimeoutSeconds := AArgs.Get('timeout', 0);

  if TimeoutSeconds > 0 then
  begin
    if TimeoutSeconds > MAX_TIMEOUT_SECONDS then
      TimeoutSeconds := MAX_TIMEOUT_SECONDS;

    TimeoutMs := TimeoutSeconds * 1000;
  end;

  if not Assigned(FOnExecCommand) then
  begin
    Result := '{"error": "exec command handler is not assigned"}';
    Exit;
  end;

  // Expand virtual path aliases in command arguments
  Command := ExpandCommandPathAliases(Command, Shell);

  Result := FOnExecCommand(Command, Shell, TimeoutMs);

  // Format byte-array output for the exec command preview
  AddExecCommandPreview(Result);
end;

function TAgentToolRuntime.DoGitCommand(const AFullCommand: string): string;
begin
  Result := FOnExecCommand(AFullCommand, 'native', -1);
end;

function TAgentToolRuntime.DoGitStatus(AArgs: TJSONObject): string;
var
  Lines: TStringList;
  I: integer;
  PreviewText: string;
begin
  if FBlockSensitiveFiles then
    Result := DoGitCommand('git status --porcelain' + GIT_SENSITIVE_PATHSPEC)
  else
    Result := DoGitCommand('git status --porcelain');

  // Skip the preview when Git returns no changes
  if Pos('(command produced no output, exit code ', Trim(Result)) = 1 then
    Exit;

  Lines := TStringList.Create;
  try
    Lines.Text := Result;

    // Exclude the command exit code from the preview
    if (Lines.Count > 0) and (Copy(Lines[Lines.Count - 1], 1, 11) = 'Exit code: ') then
      Lines.Delete(Lines.Count - 1);

    for I := 0 to Lines.Count - 1 do
    begin
      if Length(Lines[I]) < 4 then
        Continue;

      // Keep the two-character porcelain status separate from the file name
      PreviewText := Copy(Lines[I], 1, 2) + #9 + Copy(Lines[I], 4, MaxInt);
      AddPreviewLine('s', 0, PreviewText);
    end;
  finally
    Lines.Free;
  end;
end;

function TAgentToolRuntime.DoGitDiff(AArgs: TJSONObject): string;
var
  RelPath, FullPath, Cmd, CheckResult, NormalizedPath: string;
begin
  RelPath := string.Empty;
  if AArgs <> nil then
    RelPath := Trim(AArgs.Get('path', string.Empty));

  if RelPath = string.Empty then
  begin
    Cmd := 'git diff';

    if FBlockSensitiveFiles then
      Cmd := Cmd + GIT_SENSITIVE_PATHSPEC;
  end
  else
  begin
    // Block direct access to Git metadata
    NormalizedPath := '/' + LowerCase(StringReplace(RelPath, '\', '/', [rfReplaceAll])) + '/';
    if Pos('/.git/', NormalizedPath) > 0 then
    begin
      Result := '{"error": "access to the .git directory is not allowed"}';
      Exit;
    end;

    // Validate the requested path before running git diff
    FullPath := SafePath(RelPath);
    if FullPath = string.Empty then
    begin
      Result := SafePathError;
      Exit;
    end;

    // Allow deleted files that are still tracked by git
    if not FileExists(FullPath) and not DirectoryExists(FullPath) then
    begin
      CheckResult := DoGitCommand('git ls-files --error-unmatch -- "' + StringReplace(RelPath, '"', '\"', [rfReplaceAll]) + '"');

      if Pos('Exit code: ', CheckResult) > 0 then
      begin
        Result := '{"error": ' + ('file not found: ' + RelPath).ToJSON + '}';
        Exit;
      end;
    end;

    Cmd := 'git diff -- "' + StringReplace(RelPath, '"', '\"', [rfReplaceAll]) + '"';
  end;

  Result := DoGitCommand(Cmd);
  AddDiffPreview(Result);
end;

function TAgentToolRuntime.DoGitLog(AArgs: TJSONObject): string;
var
  Limit: integer;
  Cmd, CommitHash, CommitMessage: string;
  Lines: TStringList;
  I, P: integer;
begin
  Limit := integer(GetIntArg(AArgs, 'limit', 20));

  if (Limit < 1) or (Limit > 200) then
  begin
    Result := '{"error": "limit must be between 1 and 200"}';
    Exit;
  end;

  Cmd := Format('git log --oneline -n %d', [Limit]);
  Result := DoGitCommand(Cmd);

  Lines := TStringList.Create;
  try
    Lines.Text := Result;

    // Exclude the command exit code from the preview
    if (Lines.Count > 0) and (Copy(Lines[Lines.Count - 1], 1, 11) = 'Exit code: ') then
      Lines.Delete(Lines.Count - 1);

    for I := 0 to Lines.Count - 1 do
    begin
      if Lines[I] = string.Empty then
        Continue;

      P := Pos(' ', Lines[I]);

      if P > 0 then
      begin
        CommitHash := Copy(Lines[I], 1, P - 1);
        CommitMessage := Copy(Lines[I], P + 1, MaxInt);
      end
      else
      begin
        CommitHash := Lines[I];
        CommitMessage := string.Empty;
      end;

      // Keep the commit hash separate from its message
      AddPreviewLine('c', 0, CommitHash + #9 + CommitMessage);
    end;
  finally
    Lines.Free;
  end;
end;

function TAgentToolRuntime.DoGitCommit(AArgs: TJSONObject): string;
var
  CommitMsg, Cmd, EscapedMsg, DiffLine, FileName: string;
  DiffLines: TStringList;
  I, P, Q, OldLine, NewLine: integer;
  InHunk: boolean;

  function HasSensitiveStagedFiles: boolean;
  var
    StagedFiles: TStringList;
    I: integer;
    FullPath: string;
  begin
    Result := False;
    StagedFiles := TStringList.Create;
    try
      StagedFiles.Text := DoGitCommand('git diff --cached --name-only');

      for I := 0 to StagedFiles.Count - 1 do
      begin
        FullPath := IncludeTrailingPathDelimiter(GetEffectiveRootPath) + StagedFiles[I];

        if IsSensitiveFile(FullPath) then
          Exit(True);
      end;
    finally
      StagedFiles.Free;
    end;
  end;

begin
  FPreview := string.Empty;
  Result := '{"error": "invalid arguments"}';
  if AArgs = nil then
    Exit;

  CommitMsg := AArgs.Get('message', '');
  if CommitMsg = '' then
  begin
    Result := '{"error": "message required"}';
    Exit;
  end;

  if FBlockSensitiveFiles then
  begin
    // Reject sensitive files that were staged before this operation
    if HasSensitiveStagedFiles then
    begin
      Result := '{"error": "commit blocked: staged changes contain sensitive files"}';
      Exit;
    end;

    // Stage changes while excluding sensitive files
    Result := DoGitCommand('git add -A' + GIT_SENSITIVE_PATHSPEC);

    // Verify that no sensitive file entered the staging area
    if HasSensitiveStagedFiles then
    begin
      Result := '{"error": "commit blocked: staged changes contain sensitive files"}';
      Exit;
    end;
  end
  else
  begin
    // Stage all changes before building the preview
    Result := DoGitCommand('git add -A');
  end;

  // Get the complete staged diff, including newly created files
  DiffLines := TStringList.Create;
  try
    DiffLines.Text := DoGitCommand('git diff --cached --no-ext-diff --unified=2 --no-color');

    OldLine := 0;
    NewLine := 0;
    InHunk := False;
    FileName := string.Empty;

    for I := 0 to DiffLines.Count - 1 do
    begin
      DiffLine := DiffLines[I];

      // Read the file name from the diff header
      if Copy(DiffLine, 1, 4) = '--- ' then
      begin
        FileName := Copy(DiffLine, 5, MaxInt);
        if Copy(FileName, 1, 2) = 'a/' then
          Delete(FileName, 1, 2);
        Continue;
      end;

      if Copy(DiffLine, 1, 4) = '+++ ' then
      begin
        if Copy(DiffLine, 5, 2) = 'b/' then
          FileName := Copy(DiffLine, 7, MaxInt);

        if FileName <> string.Empty then
          AddPreviewLine('f', 0, FileName);

        Continue;
      end;

      // Read the starting line numbers from each diff hunk
      if Copy(DiffLine, 1, 3) = '@@ ' then
      begin
        P := Pos('-', DiffLine);
        Q := P + 1;
        while (Q <= Length(DiffLine)) and (DiffLine[Q] in ['0'..'9']) do
          Inc(Q);

        if (P > 0) and TryStrToInt(Copy(DiffLine, P + 1, Q - P - 1), OldLine) then
        begin
          P := Pos('+', DiffLine);
          Q := P + 1;
          while (Q <= Length(DiffLine)) and (DiffLine[Q] in ['0'..'9']) do
            Inc(Q);

          if (P > 0) and TryStrToInt(Copy(DiffLine, P + 1, Q - P - 1), NewLine) then
            InHunk := True;
        end;

        Continue;
      end;

      if not InHunk or (DiffLine = string.Empty) then
        Continue;

      case DiffLine[1] of
        ' ':
        begin
          AddPreviewLine('=', NewLine, Copy(DiffLine, 2, MaxInt));
          Inc(OldLine);
          Inc(NewLine);
        end;
        '-':
        begin
          AddPreviewLine('-', OldLine, Copy(DiffLine, 2, MaxInt));
          Inc(OldLine);
        end;
        '+':
        begin
          AddPreviewLine('+', NewLine, Copy(DiffLine, 2, MaxInt));
          Inc(NewLine);
        end;
        '\':
          Continue;
        else
          InHunk := False;
      end;
    end;
  finally
    DiffLines.Free;
  end;

  // Escape double quotes for cmd.exe: wrap in double quotes, replace " with ""
  EscapedMsg := StringReplace(CommitMsg, '"', '""', [rfReplaceAll]);
  Cmd := 'git commit -m "' + EscapedMsg + '"';
  Result := DoGitCommand(Cmd);

  // Do not show changes as committed when Git reports an error
  if (Pos('fatal:', LowerCase(Result)) > 0) or (Pos('error:', LowerCase(Result)) > 0) then
    FPreview := string.Empty;
end;

function TAgentToolRuntime.DoAskUser(AArgs: TJSONObject): string;
var
  Call: TAgentToolAskUserCall;
  Question, Answer: string;
  Allow: boolean;
begin
  Result := '{"error": "no OnAskUser handler"}';
  if not Assigned(FOnAskUser) then
    Exit;

  Question := string.Empty;
  if AArgs <> nil then
    Question := AArgs.Get('question', '');
  if Question = string.Empty then
  begin
    Result := '{"error": "question required"}';
    Exit;
  end;

  if Assigned(FOnLog) then
    FOnLog(Format('AskUser question="%s"', [Question.Preview(FPreviewLimit)]), 'tool');

  Call := TAgentToolAskUserCall.Create;
  try
    Call.Handler := FOnAskUser;
    Call.Sender := FEventSender;
    Call.Question := Question;
    Call.Answer := string.Empty;
    Call.Allow := True;

    TThread.Synchronize(nil, @Call.Invoke);

    Allow := Call.Allow;
    Answer := Call.Answer;
  finally
    Call.Free;
  end;

  if Allow then
    Result := '{"answer": ' + Answer.ToJSON + '}'
  else
    Result := '{"error": "user cancelled the question"}';
end;

function TAgentToolRuntime.DoSuggestInput(AArgs: TJSONObject): string;
var
  Call: TAgentToolSuggestInputCall;
  Text: string;
begin
  Result := '{"error": "no OnSuggestInput handler"}';
  if not Assigned(FOnSuggestInput) then
    Exit;

  Text := string.Empty;
  if AArgs <> nil then
  begin
    Text := AArgs.Get('text', string.Empty);

    // Accept question as an alternative parameter name
    if Text = string.Empty then
      Text := AArgs.Get('question', string.Empty);
  end;

  if Text = string.Empty then
  begin
    Result := '{"error": "text required"}';
    Exit;
  end;

  Call := TAgentToolSuggestInputCall.Create;
  try
    Call.Handler := FOnSuggestInput;
    Call.Sender := FEventSender;
    Call.Text := Text;

    TThread.Synchronize(nil, @Call.Invoke);
  finally
    Call.Free;
  end;

  Result := '{"ok": true, "message": "Text submitted as a user input suggestion"}';
end;

function TAgentToolRuntime.CheckUrlSafety(const AUrl: string; out AErrorMsg: string): boolean;
var
  Host: string;
begin
  Result := False;
  AErrorMsg := string.Empty;

  if not IsSafeHttpUrl(AUrl, Host) then
  begin
    AErrorMsg := 'only http and https urls are allowed';
    Exit;
  end;

  // Whitelist takes priority when configured
  if FWebOptions.AllowedHosts.Count > 0 then
  begin
    if FWebOptions.AllowedHosts.IndexOf(Host) < 0 then
    begin
      AErrorMsg := 'host not in allowed list: ' + Host;
      Exit;
    end;
  end;

  if FWebOptions.BlockLocalhost and IsLocalhostAddress(Host) then
  begin
    AErrorMsg := 'localhost access is blocked: ' + Host;
    Exit;
  end;

  if FWebOptions.BlockPrivateIPs and IsPrivateAddress(Host) then
  begin
    AErrorMsg := 'private address access is blocked: ' + Host;
    Exit;
  end;

  Result := True;
end;

function TAgentToolRuntime.DoWebFetchInternal(const AUrl: string; out AContent, AErrorMsg: string): boolean;
var
  Headers, Cookies, ResponseHeaders: TStringList;
  Err: boolean;
  Tm: TTimeout;
begin
  Result := False;
  AContent := '';
  AErrorMsg := '';
  Headers := TStringList.Create;
  Cookies := TStringList.Create;
  ResponseHeaders := nil;
  try
    try
      // Synapse timeouts apply to each send and recv operation, no external abort
      Tm.Connection := FWebOptions.RequestTimeout;
      Tm.Request := FWebOptions.RequestTimeout;
      AContent := TNetwork.WebRequest(wmGet, AUrl, '', Headers, FWebOptions.UserAgent, '',
        'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8', False, Default(TProxy), Tm,
        Cookies, ResponseHeaders, Err);
      if Err then
      begin
        AErrorMsg := 'http request failed: ' + AContent;
        AContent := '';
        Exit;
      end;
      Result := True;
    except
      on E: Exception do
      begin
        AErrorMsg := 'request error: ' + E.Message;
        AContent := '';
        Result := False;
      end;
    end;
  finally
    Headers.Free;
    Cookies.Free;
    ResponseHeaders.Free;
  end;
end;

function TAgentToolRuntime.DoWebFetch(AArgs: TJSONObject): string;
var
  Url, Content, ErrorMsg: string;
begin
  Result := '{"error": "invalid arguments"}';
  if AArgs = nil then
    Exit;
  Url := Trim(AArgs.Get('url', ''));
  if Url = '' then
  begin
    Result := '{"error": "url required"}';
    Exit;
  end;
  if not CheckUrlSafety(Url, ErrorMsg) then
  begin
    Result := '{"error": ' + ErrorMsg.ToJSON + '}';
    Exit;
  end;
  // Skip request entirely when cancellation is already requested
  if Assigned(FOnCancelled) and FOnCancelled() then
  begin
    Result := '{"error": "cancelled by user"}';
    Exit;
  end;
  if Assigned(FOnLog) then
    FOnLog(Format('WebFetch url="%s"', [Url.Preview(FPreviewLimit)]), 'tool');
  if not DoWebFetchInternal(Url, Content, ErrorMsg) then
  begin
    Result := '{"error": ' + ErrorMsg.ToJSON + '}';
    Exit;
  end;
  if Length(Content) > FWebOptions.MaxResponseBytes then
    Content := Copy(Content, 1, FWebOptions.MaxResponseBytes) + #10 + '[truncated to ' +
      IntToStr(FWebOptions.MaxResponseBytes) + ' bytes]';
  if FWebOptions.StripHtml then
    Content := Content.StripHtmlTags;

  AddPreviewLine('f', 0, Url);
  AddPreviewText(Content);

  Result := '{"url": ' + Url.ToJSON + ', "content": ' + Content.ToJSON + '}';
end;

function TAgentToolRuntime.DoWebSearch(AArgs: TJSONObject): string;
var
  Query, Template, Url, Content, ErrorMsg: string;
begin
  Result := '{"error": "invalid arguments"}';
  if AArgs = nil then
    Exit;
  Query := Trim(AArgs.Get('query', ''));
  if Query = '' then
  begin
    Result := '{"error": "query required"}';
    Exit;
  end;
  Template := FWebOptions.SearchUrl;
  if Template = '' then
  begin
    Result := '{"error": "search url not configured"}';
    Exit;
  end;
  Url := StringReplace(Template, '{query}', Query.UrlEncode, [rfReplaceAll]);
  // Apply the same safety checks as web_fetch, search URL comes from config
  if not CheckUrlSafety(Url, ErrorMsg) then
  begin
    Result := '{"error": ' + ErrorMsg.ToJSON + '}';
    Exit;
  end;
  // Skip request entirely when cancellation is already requested
  if Assigned(FOnCancelled) and FOnCancelled() then
  begin
    Result := '{"error": "cancelled by user"}';
    Exit;
  end;
  if Assigned(FOnLog) then
    FOnLog(Format('WebSearch query="%s" url="%s"', [Query.Preview(FPreviewLimit), Url.Preview(FPreviewLimit)]), 'tool');
  if not DoWebFetchInternal(Url, Content, ErrorMsg) then
  begin
    Result := '{"error": ' + TJSONString.Create(ErrorMsg).AsJSON + '}';
    Exit;
  end;
  if Length(Content) > FWebOptions.MaxResponseBytes then
    Content := Copy(Content, 1, FWebOptions.MaxResponseBytes) + #10 + '[truncated to ' +
      IntToStr(FWebOptions.MaxResponseBytes) + ' bytes]';
  if FWebOptions.StripHtml then
    Content := Content.StripHtmlTags;

  AddPreviewLine('f', 0, Format(rsToolSearch, [Query]));
  AddPreviewText(Content);

  Result := '{"query": ' + Query.ToJSON + ', "content": ' + Content.ToJSON + '}';
end;

function TAgentToolRuntime.DoSkillSearch(AArgs: TJSONObject): string;
var
  Query, ErrorMsg: string;
  Data, SkillsData: TJSONData;
  Skills: TJSONArray;
  Item: TJSONObject;
  Name, ID, Source, Description: string;
  Installs, I: integer;
begin
  Result := '{"error":"invalid arguments"}';

  if AArgs = nil then
    Exit;

  Query := Trim(AArgs.Get('query', string.Empty));

  if Query = string.Empty then
  begin
    Result := '{"error":"query required"}';
    Exit;
  end;

  if Trim(FSkills.Path) = string.Empty then
  begin
    Result := '{"error":"SkillsPath is not configured"}';
    Exit;
  end;

  if Assigned(FOnCancelled) and FOnCancelled() then
  begin
    Result := '{"error":"cancelled by user"}';
    Exit;
  end;

  if Assigned(FOnLog) then
    FOnLog('SkillSearch query="' + Query.Preview(FPreviewLimit) + '"', 'tool');

  // Keep the original JSON as the tool result
  Result := FSkills.Search(Query, ErrorMsg);

  if ErrorMsg <> string.Empty then
  begin
    Result := '{"error":' + ErrorMsg.ToJSON + '}';
    Exit;
  end;

  Data := nil;
  try
    try
      Data := GetJSON(Result);

      if not (Data is TJSONObject) then
      begin
        AddPreviewText(Result);
        Exit;
      end;

      SkillsData := TJSONObject(Data).Find('skills');

      if not (SkillsData is TJSONArray) then
      begin
        AddPreviewText(Result);
        Exit;
      end;

      Skills := TJSONArray(SkillsData);

      AddPreviewLine('f', 0, rsToolSkillSearchHeader);
      AddPreviewLine('f', 0, Format(rsToolQuery, [Query]));
      AddPreviewLine('f', 0, Format(rsToolFound, [Skills.Count]));

      for I := 0 to Skills.Count - 1 do
      begin
        if not (Skills.Items[I] is TJSONObject) then
          Continue;

        Item := TJSONObject(Skills.Items[I]);

        ID := Item.Get('id', string.Empty);
        Name := Item.Get('name', string.Empty);

        if Name = string.Empty then
          Name := Item.Get('skillId', ID);

        Source := Item.Get('source', string.Empty);
        Description := Trim(Item.Get('description', string.Empty));
        Installs := Item.Get('installs', 0);

        // Display each skill as a separate section
        AddPreviewLine('f', 0, string.Empty);
        AddPreviewLine('+', 0, IntToStr(I + 1) + '. ' + Name);

        if ID <> string.Empty then
          AddPreviewLine('f', 0, Format(rsToolSkillId, [ID]));

        if Source <> string.Empty then
          AddPreviewLine('f', 0, Format(rsToolSkillSource, [Source]));

        AddPreviewLine('f', 0, Format(rsToolSkillInstalls, [Installs]));

        if Description <> string.Empty then
          AddPreviewText(Description);
      end;

      if Skills.Count = 0 then
        AddPreviewLine('f', 0, rsToolNoSkillsFound);

    except
      // Preserve the original result if preview formatting fails
      AddPreviewText(Result);
    end;
  finally
    Data.Free;
  end;
end;

function TAgentToolRuntime.DoSkillFetch(AArgs: TJSONObject): string;
var
  ID, ErrorMsg: string;
  Data: TJSONData;
begin
  Result := '{"error":"invalid arguments"}';

  if AArgs = nil then
    Exit;

  ID := Trim(AArgs.Get('id', string.Empty));

  if ID = string.Empty then
  begin
    Result := '{"error":"skill id required"}';
    Exit;
  end;

  if Trim(FSkills.Path) = string.Empty then
  begin
    Result := '{"error":"SkillsPath is not configured"}';
    Exit;
  end;

  if Assigned(FOnCancelled) and FOnCancelled() then
  begin
    Result := '{"error":"cancelled by user"}';
    Exit;
  end;

  if Assigned(FOnLog) then
    FOnLog('SkillFetch id="' + ID.Preview(FPreviewLimit) + '"', 'tool');

  Result := FSkills.Fetch(ID, ErrorMsg);

  if ErrorMsg <> string.Empty then
  begin
    Result := '{"error":' + ErrorMsg.ToJSON + '}';
    Exit;
  end;

  // Display installed skill information as an added-file preview
  AddPreviewLine('+', 0, Format(rsToolInstalledSkill, [ID]));

  Data := nil;
  try
    Data := GetJSON(Result);
    AddPreviewText(Data.FormatJSON);
  except
    AddPreviewText(Result);
  end;
  Data.Free;
end;

function TAgentToolRuntime.DoLoadSkill(AArgs: TJSONObject): string;
var
  Name, Resource, Content, ErrorMsg, SearchError, SkillID, SkillName: string;
  SearchData, SkillsData: TJSONData;
  Skills: TJSONArray;
  Item: TJSONObject;
  Lines: TStringList;
  I, P: integer;
  Found: boolean;
begin
  Result := '{"error":"invalid arguments"}';

  if AArgs = nil then
    Exit;

  Name := Trim(AArgs.Get('name', string.Empty));
  Resource := Trim(AArgs.Get('resource', string.Empty));

  // Accept a full skill ID and resolve it to the installed directory name
  P := LastDelimiter('/', Name);
  if (P > 0) and (LastDelimiter('/', Copy(Name, 1, P - 1)) > 0) then
    Name := Copy(Name, P + 1, MaxInt);

  if Name = string.Empty then
  begin
    Result := '{"error":"skill name required"}';
    Exit;
  end;

  if Assigned(FOnCancelled) and FOnCancelled() then
  begin
    Result := '{"error":"cancelled by user"}';
    Exit;
  end;

  if not FSkills.GetSkill(Name, Resource, Content, ErrorMsg) then
  begin
    // Check whether the skill is installed but the requested resource is missing
    if FSkills.GetSkill(Name, 'SKILL.md', Content, SearchError) then
    begin
      Result := '{"error":' + ErrorMsg.ToJSON + '}';
      Exit;
    end;

    // Install the skill automatically when a download URL is configured
    if (FSkills.Options = nil) or (Trim(FSkills.Options.DownloadUrl) = string.Empty) then
    begin
      Result := '{"error":' + ErrorMsg.ToJSON + '}';
      Exit;
    end;

    if Trim(FSkills.Path) = string.Empty then
    begin
      Result := '{"error":"SkillsPath is not configured"}';
      Exit;
    end;

    if Assigned(FOnCancelled) and FOnCancelled() then
    begin
      Result := '{"error":"cancelled by user"}';
      Exit;
    end;

    if Assigned(FOnLog) then
      FOnLog('SkillSearch query="' + Name.Preview(FPreviewLimit) + '"', 'tool');

    SearchData := nil;
    try
      SearchError := string.Empty;
      SearchData := GetJSON(FSkills.Search(Name, SearchError));

      if (SearchError <> string.Empty) or not (SearchData is TJSONObject) then
      begin
        if SearchError = string.Empty then
          SearchError := 'invalid skill search response';

        Result := '{"error":' + SearchError.ToJSON + '}';
        Exit;
      end;

      SkillsData := TJSONObject(SearchData).Find('skills');

      if not (SkillsData is TJSONArray) then
      begin
        Result := '{"error":"skills search response has no skills array"}';
        Exit;
      end;

      Skills := TJSONArray(SkillsData);
      SkillID := string.Empty;
      Found := False;

      // Find an exact skill name or ID match
      for I := 0 to Skills.Count - 1 do
      begin
        if not (Skills.Items[I] is TJSONObject) then
          Continue;

        Item := TJSONObject(Skills.Items[I]);
        SkillID := Trim(Item.Get('id', string.Empty));
        SkillName := Trim(Item.Get('name', string.Empty));

        if SkillName = string.Empty then
          SkillName := Trim(Item.Get('skillId', string.Empty));

        P := LastDelimiter('/', SkillID);

        if SameText(SkillID, Name) or SameText(SkillName, Name) or ((P > 0) and SameText(Copy(SkillID, P + 1, MaxInt), Name)) then
        begin
          Found := True;
          Break;
        end;

        SkillID := string.Empty;
      end;
    finally
      SearchData.Free;
    end;

    if not Found or (SkillID = string.Empty) then
    begin
      Result := '{"error":' + ('skill not found in search results: ' + Name).ToJSON + '}';
      Exit;
    end;

    if Assigned(FOnCancelled) and FOnCancelled() then
    begin
      Result := '{"error":"cancelled by user"}';
      Exit;
    end;

    if Assigned(FOnLog) then
      FOnLog('SkillFetch id="' + SkillID.Preview(FPreviewLimit) + '"', 'tool');

    SearchError := string.Empty;
    FSkills.Fetch(SkillID, SearchError);

    if SearchError <> string.Empty then
    begin
      Result := '{"error":' + SearchError.ToJSON + '}';
      Exit;
    end;

    AddPreviewLine('+', 0, Format(rsToolInstalledSkill, [SkillID]));

    if not FSkills.GetSkill(Name, Resource, Content, ErrorMsg) then
    begin
      Result := '{"error":' + ErrorMsg.ToJSON + '}';
      Exit;
    end;
  end;

  // Display the loaded skill as a numbered file preview
  if Resource = string.Empty then
    Resource := 'SKILL.md';

  AddPreviewLine('f', 0, Format(rsToolSkill, [Name, Resource]));

  Lines := TStringList.Create;
  try
    Lines.Text := Content;

    for I := 0 to Lines.Count - 1 do
      AddPreviewLine('=', I + 1, Lines[I]);
  finally
    Lines.Free;
  end;

  Result := '{"name":' + Name.ToJSON + ',"resource":' + Resource.ToJSON + ',"content":' + Content.ToJSON + '}';
end;

procedure TAgentToolRuntime.AddPreviewLine(AKind: char; ALineNumber: integer; const AText: string);
begin
  if FPreview <> string.Empty then
    FPreview := FPreview + LineEnding;

  FPreview := FPreview + AKind + #9 + IntToStr(ALineNumber) + #9 + AText;
end;

procedure TAgentToolRuntime.AddPreviewLimitMarker(AMaxBytes: int64);
begin
  if FPreview = string.Empty then
    Exit;

  FPreview := FPreview + Format(rsToolPreviewLimit, [IntToStr(AMaxBytes)]);
end;

procedure TAgentToolRuntime.AddPreviewText(const AText: string);
var
  Lines: TStringList;
  I: integer;
begin
  if AText = string.Empty then
    Exit;

  Lines := TStringList.Create;
  try
    Lines.Text := AText;

    for I := 0 to Lines.Count - 1 do
      if Lines[I] <> string.Empty then
        AddPreviewLine('f', 0, Lines[I]);
  finally
    Lines.Free;
  end;
end;

procedure TAgentToolRuntime.AddExecCommandPreview(const AText: string);
const
  MIN_BYTE_ARRAY_ITEMS = 8;
  MAX_BYTE_PREVIEW_ITEMS = 16;
var
  Lines: TStringList;
  I, ByteCount, DisplayCount: integer;
  ByteValue: int64;
  IsByteArray: boolean;
  PreviewText: string;
begin
  if AText = string.Empty then
    Exit;

  Lines := TStringList.Create;
  try
    Lines.Text := AText;

    // Detect PowerShell byte arrays formatted as one value per line
    ByteCount := 0;
    IsByteArray := True;

    for I := 0 to Lines.Count - 1 do
    begin
      if Trim(Lines[I]) = string.Empty then
        Continue;

      if not TryStrToInt64(Trim(Lines[I]), ByteValue) or (ByteValue < 0) or (ByteValue > 255) then
      begin
        IsByteArray := False;
        Break;
      end;

      Inc(ByteCount);
    end;

    if IsByteArray and (ByteCount >= MIN_BYTE_ARRAY_ITEMS) then
    begin
      PreviewText := '[';
      DisplayCount := 0;

      for I := 0 to Lines.Count - 1 do
      begin
        if Trim(Lines[I]) = string.Empty then
          Continue;

        if DisplayCount >= MAX_BYTE_PREVIEW_ITEMS then
          Break;

        if DisplayCount > 0 then
          PreviewText := PreviewText + ', ';

        PreviewText := PreviewText + Trim(Lines[I]);
        Inc(DisplayCount);
      end;

      if ByteCount > MAX_BYTE_PREVIEW_ITEMS then
        PreviewText := PreviewText + ', ...';

      PreviewText := PreviewText + '] (' + IntToStr(ByteCount) + ' bytes)';
      AddPreviewLine('f', 0, PreviewText);
      Exit;
    end;

    // Preserve normal multiline command output
    for I := 0 to Lines.Count - 1 do
      if Lines[I] <> string.Empty then
        AddPreviewLine('f', 0, Lines[I]);
  finally
    Lines.Free;
  end;
end;

procedure TAgentToolRuntime.SetErrorPreview(const AToolName, AResult: string);
var
  Data: TJSONData;
  ErrorData: TJSONData;
  Lines: TStringList;
  ErrorMessage, ErrorType, LowerMessage, Part: string;
  ExitCode, ExitCodePos, I, P, Q: integer;
  IsShellError: boolean;

  function ContainsText(const AText: string): boolean;
  begin
    Result := Pos(AText, LowerMessage) > 0;
  end;

  function DecodePowerShellError(const AText: string): string;
  var
    TextData, ErrorPart: string;
    StartPos, EndPos: integer;
  begin
    Result := string.Empty;
    TextData := AText;

    // Extract only PowerShell error records from CLIXML
    while True do
    begin
      StartPos := Pos('<S S="Error">', TextData);
      if StartPos = 0 then
        Break;

      Inc(StartPos, Length('<S S="Error">'));
      EndPos := Pos('</S>', Copy(TextData, StartPos, MaxInt));
      if EndPos = 0 then
        Break;

      ErrorPart := Copy(TextData, StartPos, EndPos - 1);

      ErrorPart := StringReplace(ErrorPart, '_x000D__x000A_', LineEnding, [rfReplaceAll]);
      ErrorPart := StringReplace(ErrorPart, '_x000D_', #13, [rfReplaceAll]);
      ErrorPart := StringReplace(ErrorPart, '_x000A_', #10, [rfReplaceAll]);
      ErrorPart := StringReplace(ErrorPart, '_x001B_', #27, [rfReplaceAll]);

      // Decode XML entities
      ErrorPart := StringReplace(ErrorPart, '&lt;', '<', [rfReplaceAll]);
      ErrorPart := StringReplace(ErrorPart, '&gt;', '>', [rfReplaceAll]);
      ErrorPart := StringReplace(ErrorPart, '&quot;', '"', [rfReplaceAll]);
      ErrorPart := StringReplace(ErrorPart, '&apos;', '''', [rfReplaceAll]);
      ErrorPart := StringReplace(ErrorPart, '&amp;', '&', [rfReplaceAll]);

      // Remove ANSI color sequences
      P := Pos(#27 + '[', ErrorPart);
      while P > 0 do
      begin
        Q := P + 2;
        while (Q <= Length(ErrorPart)) and not (ErrorPart[Q] in ['A'..'Z', 'a'..'z']) do
          Inc(Q);

        if Q <= Length(ErrorPart) then
          Delete(ErrorPart, P, Q - P + 1)
        else
          Delete(ErrorPart, P, MaxInt);

        P := Pos(#27 + '[', ErrorPart);
      end;

      if Result <> string.Empty then
        Result := Result + LineEnding;
      Result := Result + ErrorPart;

      // Continue with the next error record
      Delete(TextData, 1, StartPos + EndPos + 2);
    end;

    Result := Trim(Result);
  end;

begin
  Data := nil;
  Lines := nil;
  ErrorMessage := string.Empty;
  IsShellError := False;

  try
    // Shell commands use their exit code instead of a JSON error object
    if SameText(AToolName, 'exec_command') and not AResult.IsJson then
    begin
      Lines := TStringList.Create;
      Lines.Text := AResult;
      ExitCodePos := -1;
      ExitCode := 0;

      // Find the exit code at the end of the command result
      for I := Lines.Count - 1 downto 0 do
      begin
        if Copy(Lines[I], 1, Length('Exit code: ')) = 'Exit code: ' then
        begin
          ExitCodePos := I;
          if not TryStrToInt(Trim(Copy(Lines[I], Length('Exit code: ') + 1, MaxInt)), ExitCode) then
            ExitCodePos := -1;
          Break;
        end;
      end;

      if (ExitCodePos < 0) or (ExitCode = 0) then
        Exit;

      IsShellError := True;

      // Remove the exit code line from the displayed error
      Lines.Delete(ExitCodePos);
      ErrorMessage := Trim(Lines.Text);

      // Decode PowerShell CLIXML while keeping CMD and Unix shell output plain
      if Pos('#< CLIXML', TrimLeft(ErrorMessage)) = 1 then
      begin
        Part := DecodePowerShellError(ErrorMessage);
        if Part <> string.Empty then
          ErrorMessage := Part
        else
          ErrorMessage := 'PowerShell command failed with exit code ' + IntToStr(ExitCode);
      end;

      if ErrorMessage = string.Empty then
        ErrorMessage := 'Command failed with exit code ' + IntToStr(ExitCode);
    end
    else
    begin
      try
        if not AResult.IsValidJson then
          Exit;

        Data := GetJSON(AResult);
      except
        Exit;
      end;

      if not (Data is TJSONObject) then
        Exit;

      ErrorData := TJSONObject(Data).Find('error');
      if ErrorData = nil then
        Exit;

      if ErrorData.JSONType = jtString then
        ErrorMessage := ErrorData.AsString
      else
        ErrorMessage := ErrorData.AsJSON;
    end;

    ErrorMessage := Trim(ErrorMessage);
    if ErrorMessage = string.Empty then
      Exit;

    LowerMessage := LowerCase(ErrorMessage);
    ErrorType := 'ERROR';
    if IsShellError then
      ErrorType := 'OPERATION FAILED';

    // Classify errors using the structured error message
    if ContainsText('file not found') or ContainsText('directory not found') or ContainsText('source not found') or
      ContainsText('no such file or directory') or ContainsText('does not exist') or ContainsText('cannot find path') or
      ContainsText('path not found') then
      ErrorType := 'FILE NOT FOUND'
    else if ContainsText('access denied') or ContainsText('permission denied') or ContainsText('outside workspace') or
      ContainsText('sensitive file pattern') or ContainsText('operation not permitted') then
      ErrorType := 'ACCESS DENIED'
    else if ContainsText('cancelled') or ContainsText('canceled') then
      ErrorType := 'CANCELLED'
    else if ContainsText('invalid arguments') or ContainsText('invalid tool arguments') or
      ContainsText('tool arguments are not valid json') or ContainsText('tool arguments must be a json object') or
      ContainsText('required') or ContainsText('must be greater than') or ContainsText('invalid line range') or
      ContainsText('invalid regex') then
      ErrorType := 'INVALID ARGUMENTS'
    else if not IsShellError and (ContainsText('validation') or ContainsText('schema')) then
      ErrorType := 'VALIDATION ERROR'
    else if not IsShellError and (ContainsText('http request') or ContainsText('request error') or
      ContainsText('network') or ContainsText('connection') or ContainsText('socket') or ContainsText('dns') or
      ContainsText('timed out') or ContainsText('timeout')) then
      ErrorType := 'NETWORK ERROR'
    else if (Copy(LowerCase(AToolName), 1, 4) = 'git_') or ContainsText('not a git repository') then
      ErrorType := 'GIT ERROR'
    else if ContainsText('failed') or ContainsText('cannot ') or ContainsText('conflict') or
      ContainsText('ambiguous') or ContainsText('too large') or ContainsText('locked') or
      ContainsText('command not found') or ContainsText('not recognized as') then
      ErrorType := 'OPERATION FAILED';

    // Replace any partial preview with the actual operation error
    FPreview := string.Empty;

    Lines := TStringList.Create;
    Lines.Text := ErrorMessage;

    if Lines.Count = 0 then
      Exit;

    AddPreviewLine('e', 0, ErrorType + #9 + Lines[0]);

    // Keep additional error details as regular preview lines
    for I := 1 to Lines.Count - 1 do
      AddPreviewLine('f', 0, Lines[I]);
  finally
    Lines.Free;
    Data.Free;
  end;
end;

procedure TAgentToolRuntime.AddDiffPreview(const AText: string);
var
  Lines: TStringList;
  DiffLine, FileName: string;
  I, P, Q, OldLine, NewLine: integer;
  InHunk: boolean;
begin
  Lines := TStringList.Create;
  try
    Lines.Text := AText;

    OldLine := 0;
    NewLine := 0;
    InHunk := False;
    FileName := string.Empty;

    for I := 0 to Lines.Count - 1 do
    begin
      DiffLine := Lines[I];

      if Copy(DiffLine, 1, 4) = '--- ' then
      begin
        FileName := Copy(DiffLine, 5, MaxInt);
        if Copy(FileName, 1, 2) = 'a/' then
          Delete(FileName, 1, 2);
        Continue;
      end;

      if Copy(DiffLine, 1, 4) = '+++ ' then
      begin
        if Copy(DiffLine, 5, 2) = 'b/' then
          FileName := Copy(DiffLine, 7, MaxInt);

        if FileName <> string.Empty then
          AddPreviewLine('f', 0, FileName);

        Continue;
      end;

      if Copy(DiffLine, 1, 3) = '@@ ' then
      begin
        P := Pos('-', DiffLine);
        Q := P + 1;
        while (Q <= Length(DiffLine)) and (DiffLine[Q] in ['0'..'9']) do
          Inc(Q);

        if (P > 0) and TryStrToInt(Copy(DiffLine, P + 1, Q - P - 1), OldLine) then
        begin
          P := Pos('+', DiffLine);
          Q := P + 1;
          while (Q <= Length(DiffLine)) and (DiffLine[Q] in ['0'..'9']) do
            Inc(Q);

          if (P > 0) and TryStrToInt(Copy(DiffLine, P + 1, Q - P - 1), NewLine) then
            InHunk := True;
        end;

        Continue;
      end;

      if not InHunk or (DiffLine = string.Empty) then
        Continue;

      case DiffLine[1] of
        ' ':
        begin
          AddPreviewLine('=', NewLine, Copy(DiffLine, 2, MaxInt));
          Inc(OldLine);
          Inc(NewLine);
        end;
        '-':
        begin
          AddPreviewLine('-', OldLine, Copy(DiffLine, 2, MaxInt));
          Inc(OldLine);
        end;
        '+':
        begin
          AddPreviewLine('+', NewLine, Copy(DiffLine, 2, MaxInt));
          Inc(NewLine);
        end;
        '\':
          Continue;
        else
          InHunk := False;
      end;
    end;
  finally
    Lines.Free;
  end;
end;

{%EndRegion}

{%Region -fold TAgentToolRegistry }

constructor TAgentToolRegistry.Create(AFeatures: TAgentFeatures; const AAgentsFileName: string;
  AMaxToolOutputBytes: integer; ASkillsOptions: TAgentSkillsOptions);
begin
  inherited Create;
  FTools := TList.Create;
  FToolAliases := TStringList.Create;
  FToolAliases.CaseSensitive := False;
  FToolAliases.NameValueSeparator := '=';
  FSkillsOptions := ASkillsOptions;

  if afFileTools in AFeatures then
    AddFileTools(AAgentsFileName, AMaxToolOutputBytes);

  if afExecCommand in AFeatures then
    AddExecTool;

  if afGit in AFeatures then
    AddGitTools;

  if afInteractive in AFeatures then
    AddInteractiveTools;

  if afFinish in AFeatures then
    AddFinishTool;

  if afWebTools in AFeatures then
    AddWebTools;

  if afPlanning in AFeatures then
    AddPlanTools;

  if afSkills in AFeatures then
    AddSkillsTools;
end;

destructor TAgentToolRegistry.Destroy;
var
  I: integer;
begin
  for I := 0 to FTools.Count - 1 do
    TAgentTool(FTools[I]).Free;
  FToolAliases.Free;
  FTools.Free;
  inherited Destroy;
end;

procedure TAgentToolRegistry.AddTool(AToolClass: TAgentToolClass; AKind: TAgentToolKind; AFeature: TAgentFeature;
  const AName, ADescription, AParameters: string);
var
  Tool: TAgentTool;
begin
  Tool := AToolClass.Create(nil);
  Tool.Name := AName;
  Tool.Description := ADescription;
  Tool.ParametersJson := AParameters;
  Tool.Kind := AKind;
  Tool.Feature := AFeature;
  Tool.ParallelSafe := IsParallelSafeTool(AName);
  FTools.Add(Tool);
end;

procedure TAgentToolRegistry.AddToolAlias(const AAlias, ATarget: string);
var
  AliasName, TargetName: string;
begin
  AliasName := Trim(AAlias);
  TargetName := Trim(ATarget);

  if (AliasName = string.Empty) or (TargetName = string.Empty) then
    Exit;

  if SameText(AliasName, TargetName) then
    Exit;

  // Aliases cannot override registered tools
  if FindTool(AliasName) <> nil then
    Exit;

  // Only registered tools can be alias targets
  if FindTool(TargetName) = nil then
    Exit;

  FToolAliases.Values[AliasName] := TargetName;
end;

function TAgentToolRegistry.ResolveToolName(const AName: string): string;
var
  CurrentName: string;
  Visited: TStringList;
  Index: integer;
begin
  Result := AName;
  CurrentName := AName;
  Visited := TStringList.Create;
  try
    Visited.CaseSensitive := False;

    // Resolve alias chains while preventing circular references
    while True do
    begin
      if Visited.IndexOf(CurrentName) >= 0 then
        Exit;

      Visited.Add(CurrentName);

      Index := FToolAliases.IndexOfName(CurrentName);
      if Index < 0 then
        Break;

      CurrentName := FToolAliases.ValueFromIndex[Index];
      if CurrentName = string.Empty then
        Exit;
    end;

    if FindTool(CurrentName) <> nil then
      Result := CurrentName;
  finally
    Visited.Free;
  end;
end;

procedure TAgentToolRegistry.AddFileTools(const AAgentsFileName: string; AMaxToolOutputBytes: integer);
const
  FEATURE = afFileTools;
begin
  AddTool(TAgentFileTool, atkListFiles, FEATURE, 'list_files',
    'List files in a directory, non-recursive. Returns {files: [...], agents_md?: "name"} ' +
    'when a local instruction file exists in that directory.',
    '{"type":"object","properties":{"path":{"type":"string","description":"Optional relative directory"}}}');

  AddTool(TAgentFileTool, atkGlob, FEATURE, 'glob',
    'Find files by glob (* and ?). Recursive by default, do NOT add ** prefix. ' + '[abc] classes unsupported. Capped at 2000 results.',
    '{"type":"object","properties":{"path":{"type":"string"},"pattern":{"type":"string"},"recursive":{"type":"boolean"}},"required":["pattern"]}');

  AddTool(TAgentFileTool, atkGrep, FEATURE, 'grep',
    'Search text inside files. Accepts pattern or query (alias for pattern). ' +
    'Optional max_results or limit controls the number of matches, default 500, maximum 500. ' +
    'Case-insensitive by default; set case_sensitive=true for case-sensitive search. ' +
    'Literal by default, but patterns starting with ^ or ending with $ or containing ' +
    '\w, \d or | (alternation) are automatically treated as regex. ' + 'The include parameter filters files by filename mask. ' +
    'Skips .git/node_modules/bin/obj. Returns file, line and text per match.',
    '{"type":"object","properties":{"path":{"type":"string","description":"File or directory, default workspace root"},"pattern":{"type":"string","description":"Text or regex pattern to find"},"query":{"type":"string","description":"Alias for pattern"},"include":{"type":"string","description":"Filename mask filter, for example *.pas"},"max_results":{"type":"integer","description":"Maximum number of matches, default 500, maximum 500"},"limit":{"type":"integer","description":"Alias for max_results"},"case_sensitive":{"type":"boolean","description":"Case-sensitive search, default false"},"recursive":{"type":"boolean","description":"Recurse, default true"},"literal":{"type":"boolean","description":"Force literal match, bypassing auto-regex detection"}}}');

  AddTool(TAgentFileTool, atkReadAgentsMd, FEATURE, 'open_agents_md',
    'Read the nearest ' + AAgentsFileName + ' for the given path, walking up to the workspace root. ' +
    'Returns {found, path, content}. Use before editing files to learn local conventions.',
    '{"type":"object","properties":{"path":{"type":"string","description":"File or directory, default workspace root"}}}');
  AddToolAlias('read_agents_md', 'open_agents_md');

  AddTool(TAgentFileTool, atkOpenFile, FEATURE, 'open_file',
    'Read a file or a specific range of lines. Required: path. ' + 'Without line parameters, reads the entire file up to max_bytes. ' +
    'For a line range, specify start_line and optionally end_line or line_count. ' +
    'Alternatively, use lines_range to provide the first and last line numbers as a string. ' +
    'A single line number specifies only the starting line. ' + 'The range is automatically converted to start_line and end_line. ' +
    'When only start_line is specified, reads from that line to the end of the file. ' +
    'Ranges extending beyond the end of the file are truncated. ' + 'MaxToolOutputBytes limits the returned content. ' +
    'Set allow_binary=true only when reading binary files as text. Binary files cannot be read by line range.',
    '{"type":"object","properties":{' + '"path":{"type":"string","description":"Relative file path"},' +
    '"start_line":{"type":"integer","description":"First line, 1-based"},' +
    '"end_line":{"type":"integer","description":"Last line, inclusive"},' +
    '"line_count":{"type":"integer","description":"Number of lines to read"},' +
    '"lines_range":{"type":"string","description":"Line range or starting line"},' +
    '"max_bytes":{"type":"integer","description":"Maximum bytes for full-file reads, default ' +
    IntToStr(AMaxToolOutputBytes) + '"},' +
    '"allow_binary":{"type":"boolean","description":"Allow binary files to be read as text, full-file mode only"}},"required":["path"]}');
  AddToolAlias('read_file', 'open_file');
  AddToolAlias('read_file_lines', 'open_file');

  AddTool(TAgentFileTool, atkFileInfo, FEATURE, 'file_info',
    'File or directory information including size, modification time, type and total line count for text files',
    '{"type":"object","properties":{"path":{"type":"string"}},"required":["path"]}');

  AddTool(TAgentFileTool, atkApplyPatch, FEATURE, 'apply_patch',
    'Apply a patch to one existing text file. Supports unified diff and Codex patch formats, including Codex patches with --- a/path and +++ b/path headers. '
    + 'Codex patches must start with *** Begin Patch and end with *** End Patch. Use either *** Update File: path or matching --- a/path and +++ b/path headers. '
    + 'The target path is extracted from Codex headers; path is optional. Unified diff requires path. Preserve exact context, indentation and line endings.',
    '{"type":"object","properties":{"path":{"type":"string","description":"Optional relative file path. Required for unified diff. For Codex patches, extracted from the patch headers if omitted."},"patch":{"type":"string","description":"Unified diff or Codex patch with *** Begin Patch and *** End Patch markers."}},"required":["patch"]}');

  AddTool(TAgentFileTool, atkWriteFile, FEATURE, 'write_file',
    'Write contents to a file, creates parent directories',
    '{"type":"object","properties":{"path":{"type":"string"},"content":{"type":"string"}},"required":["path","content"]}');

  AddTool(TAgentFileTool, atkEditFile, FEATURE, 'edit_file',
    'Replace exact string in a file. old_string must occur exactly once unless replace_all=true',
    '{"type":"object","properties":{"path":{"type":"string"},"old_string":{"type":"string"},"new_string":{"type":"string"},"replace_all":{"type":"boolean"}},"required":["path","old_string","new_string"]}');

  AddTool(TAgentFileTool, atkInsertCode, FEATURE, 'insert_code',
    'Insert text before a 1-based line number. Use line_count + 1 to append at the end.',
    '{"type":"object","properties":{"path":{"type":"string"},"line":{"type":"integer","description":"1-based insertion position, line_count + 1 appends"},"content":{"type":"string"}},"required":["path","line","content"]}');

  AddTool(TAgentFileTool, atkReplaceRange, FEATURE, 'replace_range',
    'Replace an inclusive 1-based line range with the supplied text. Use the same start_line and end_line to replace one line.',
    '{"type":"object","properties":{"path":{"type":"string"},"start_line":{"type":"integer","description":"First line, 1-based"},"end_line":{"type":"integer","description":"Last line, inclusive"},"content":{"type":"string","description":"Replacement text, may be empty to delete the range"}},"required":["path","start_line","end_line","content"]}');

  AddTool(TAgentFileTool, atkDeleteFile, FEATURE, 'delete_file',
    'Delete a file',
    '{"type":"object","properties":{"path":{"type":"string"}},"required":["path"]}');

  AddTool(TAgentFileTool, atkMoveFile, FEATURE, 'move_file',
    'Move or rename a file',
    '{"type":"object","properties":{"source":{"type":"string"},"destination":{"type":"string"}},"required":["source","destination"]}');

  AddTool(TAgentFileTool, atkCopyFile, FEATURE, 'copy_file',
    'Copy a file',
    '{"type":"object","properties":{"source":{"type":"string"},"destination":{"type":"string"}},"required":["source","destination"]}');

  AddTool(TAgentFileTool, atkCreateDirectory, FEATURE, 'create_directory',
    'Create a directory and all parent directories',
    '{"type":"object","properties":{"path":{"type":"string"}},"required":["path"]}');

  // Keep the configured instruction file name in the list_files description.
  TAgentTool(FTools[0]).Description :=
    'List files in a directory, non-recursive. Returns {files: [...], agents_md?: "name"} ' + 'when a local ' +
    AAgentsFileName + ' exists in that directory.';
end;

procedure TAgentToolRegistry.AddExecTool;
const
  EXEC_DESCRIPTION =
    'Execute shell commands or multi-line scripts in the workspace. ' +
    'IMPORTANT: Prefer specialized tools whenever they can perform the requested task. ' +
    'Use file tools for listing, searching, reading, inspecting, creating, editing, ' +
    'moving and deleting files. Use Git tools for Git operations. ' + 'Use Web and Skills tools for their respective operations. ' +
    'Do NOT use exec_command as a substitute for an available specialized tool. ' +
    'Do NOT use shell commands for routine file operations, file searches or Git tasks ' +
    'when a dedicated tool provides the required functionality. ' +
    'Use exec_command only when no specialized tool can perform the task, ' +
    'or when shell execution is specifically required, such as building, testing, ' +
    'running programs, system commands, pipelines or complex scripts. ' + 'Required: command. Optional: shell, timeout. ' +
    'timeout is the maximum execution time in seconds; default uses the configured application timeout. ';
begin
  {$IFDEF WINDOWS}
  AddTool(TAgentExecTool, atkExecCommand, afExecCommand, 'exec_command',
    EXEC_DESCRIPTION + 'Use cmd, powershell or pwsh for Windows. Omit shell or use native for the configured shell. ' +
    'Select the shell matching the command syntax.',
    '{"type":"object","properties":{' + '"command":{"type":"string","description":"Required command or complete multi-line script"},' +
    '"shell":{"type":"string","enum":["native","cmd","powershell","pwsh"],"description":"Optional shell; native or omitted uses the configured shell"},'
    + '"timeout":{"type":"integer","description":"Optional execution timeout in seconds; 1 to 3600, default uses the configured application timeout"}'
    + '},"required":["command"]}');
  {$ELSE}
  AddTool(TAgentExecTool, atkExecCommand, afExecCommand, 'exec_command',
    EXEC_DESCRIPTION +
    'Use sh, bash, zsh or fish for Unix. Omit shell or use native for the configured shell. ' +
    'Select the shell matching the command syntax.',
    '{"type":"object","properties":{' + '"command":{"type":"string","description":"Required command or complete multi-line script"},' +
    '"shell":{"type":"string","enum":["native","sh","bash","zsh","fish"],"description":"Optional shell; native or omitted uses the configured shell"},'
    + '"timeout":{"type":"integer","description":"Optional execution timeout in seconds; 1 to 3600, default uses the configured application timeout"}'
    + '},"required":["command"]}');
  {$ENDIF}
end;

procedure TAgentToolRegistry.AddGitTools;
begin
  AddTool(TAgentGitTool, atkGitStatus, afGit, 'git_status',
    'Show Git working tree status. No parameters.',
    '{"type":"object","properties":{}}');

  AddTool(TAgentGitTool, atkGitDiff, afGit, 'git_diff',
    'Show unstaged Git changes. Optional path limits the diff to one file.',
    '{"type":"object","properties":{"path":{"type":"string","description":"Optional file path"}}}');

  AddTool(TAgentGitTool, atkGitLog, afGit, 'git_log',
    'Show recent Git commits. Optional limit defaults to 20 and is capped at 200.',
    '{"type":"object","properties":{"limit":{"type":"integer","description":"Maximum number of commits, default 20, maximum 200"}}}');

  AddTool(TAgentGitTool, atkGitCommit, afGit, 'git_commit',
    'Stage all changes and create a Git commit. Required message.',
    '{"type":"object","properties":{"message":{"type":"string","description":"Commit message"}},"required":["message"]}');
end;

procedure TAgentToolRegistry.AddInteractiveTools;
begin
  AddTool(TAgentInteractiveTool, atkAskUser, afInteractive, 'ask_user',
    'Ask the user a question and wait for the answer. Required question.',
    '{"type":"object","properties":{"question":{"type":"string","description":"Question to ask the user"}},"required":["question"]}');

  AddTool(TAgentInteractiveTool, atkSuggestInput, afInteractive, 'suggest_input',
    'Use this tool when the user asks you to create or prepare text that they intend to enter, paste, send or execute. ' +
    'Examples include commands, scripts, code, prompts, messages. ' +
    'You MUST use this tool instead of printing the requested ready-to-use text in your response. ' +
    'The text will appear in the user input field, where it can be reviewed and edited. ' +
    'This tool NEVER executes or sends the text. Required: text.',
    '{"type":"object","properties":{"text":{"type":"string","description":"Complete text to insert into the user input field"}},"required":["text"]}');
end;

procedure TAgentToolRegistry.AddPlanTools;
const
  PLAN_SCHEMA =
    '{"type":"object","properties":{' + '"goal":{"type":"string"},' + '"steps":{"type":"array","items":{' +
    '"type":"object","properties":{' + '"id":{"type":"string"},' + '"title":{"type":"string"},' +
    '"description":{"type":"string"},' + '"substeps":{"type":"array","minItems":1,"items":{' +
    '"type":"object","properties":{' + '"id":{"type":"string"},' + '"title":{"type":"string"},' +
    '"description":{"type":"string"}' + '},"required":["id"],"anyOf":[' + '{"required":["title"]},' +
    '{"required":["description"]}' + ']}' + '}},"required":["id"],"anyOf":[' + '{"required":["title"]},' +
    '{"required":["description"]}' + ']' + '}}' + '},"required":["steps"]}';
begin
  AddTool(TAgentPlanTool, atkSubmitPlan, afPlanning, 'submit_plan',
    'Submit a new execution plan. Use small, independently verifiable steps. ' +
    'A new plan can replace the existing plan only when its status is completed. ' +
    'Use substeps to divide large steps into smaller executable tasks, for example one substep per file. ' +
    'Every step requires id and title. Executable steps must omit the substeps property and require description. ' +
    'Parent steps must contain 1 to 100 substeps; their description is optional and defaults to title. ' +
    'A parent step is completed automatically after all its substeps.',
    '{"type":"object","properties":{"plan":{"anyOf":[' + PLAN_SCHEMA +
    ',{"type":"string","description":"JSON-encoded plan object"}]}},"required":["plan"]}');

  AddTool(TAgentPlanTool, atkUpdatePlan, afPlanning, 'update_plan',
    'Modify the existing plan using exactly one operation: insert, remove or update. ' +
    'These are the only supported operations. Never replace the entire plan using update_plan. ' +
    'Use submit_plan only when the previous plan is completed. ' +
    'insert: insert new steps using the steps array. Optional after_id inserts them after an existing step or substep. Without after_id, insert them at the beginning. '
    + 'Example: {"operation":"insert","after_id":"step_1","steps":[{"id":"step_new","title":"New step"}]}. ' +
    'remove: remove steps by ID. Use ids as an array of strings, steps as an array of IDs or objects containing id, or step_id as a single ID. '
    + 'Example: {"operation":"remove","ids":["step_2"]}. ' +
    'Completed steps and their parents cannot be removed. Active steps and their parents cannot be removed either. ' +
    'update: modify existing steps using the steps array. Each item requires id and at least one of title or description. ' +
    'Completed steps cannot be modified. Omitted fields remain unchanged. ' +
    'Example: {"operation":"update","steps":[{"id":"step_2","title":"Updated title"}]}. ' +
    'All operations preserve existing steps, statuses, results and substeps unless explicitly modified or removed. ' +
    'Do not provide status or result fields; they are managed automatically.',
    '{"type":"object","properties":{' + '"operation":{"type":"string","enum":["insert","remove","update"]},' +
    '"after_id":{"type":"string","description":"ID of the step or substep after which to insert"},' +
    '"step_id":{"type":"string","description":"Single step ID to remove"},' +
    '"ids":{"type":"array","items":{"type":"string"},"minItems":1},' + '"steps":{"type":"array","items":{"anyOf":[' +
    '{"type":"string"},' + '{"type":"object","properties":{"id":{"type":"string"},"title":{"type":"string"},"description":{"type":"string"},'
    + '"substeps":{"type":"array","minItems":1,"items":{"type":"object","properties":{' +
    '"id":{"type":"string"},"title":{"type":"string"},"description":{"type":"string"}' +
    '},"required":["id"],"anyOf":[{"required":["title"]},{"required":["description"]}]}}},' + '"required":["id"]}]}}' + '}}');

  AddTool(TAgentPlanTool, atkCompleteStep, afPlanning, 'complete_step',
    'REQUIRED to complete the current executable task. This is the only tool that marks a task as completed and advances the plan. ' +
    'Call it immediately after finishing the current task, using its exact ID as step_id and a concise result. ' +
    'For a parent with substeps, complete the current substep ID, not the parent ID. ' +
    'A parent is completed automatically after all its substeps are completed.',
    '{"type":"object","properties":{"step_id":{"type":"string"},"result":{"type":"string"}},"required":["step_id","result"]}');
end;

procedure TAgentToolRegistry.AddFinishTool;
begin
  AddTool(TAgentFinishTool, atkFinish, afFinish, 'finish',
    'Signal that the task is complete. No parameters. Put the complete final answer in the regular assistant message before calling this tool.',
    '{"type":"object","properties":{}}');
end;

procedure TAgentToolRegistry.AddWebTools;
begin
  AddTool(TAgentWebTool, atkWebFetch, afWebTools, 'web_fetch',
    'Fetch an HTTP or HTTPS URL using GET. Returns page content as text, optionally with HTML stripped. Required url.',
    '{"type":"object","properties":{"url":{"type":"string","description":"Full HTTP or HTTPS URL"}},"required":["url"]}');

  AddTool(TAgentWebTool, atkWebSearch, afWebTools, 'web_search',
    'Search the web using the configured search engine. Returns search page content as text. Required query.',
    '{"type":"object","properties":{"query":{"type":"string","description":"Search terms"}},"required":["query"]}');
end;

procedure TAgentToolRegistry.AddSkillsTools;
const
  FEATURE = afSkills;
var
  SearchHost, DownloadHost: string;
  SearchDescription, FetchDescription: string;

  function GetUrlHost(const AUrl: string): string;
  var
    S: string;
    P, I: integer;
  begin
    S := Trim(AUrl);
    P := Pos('://', S);

    if P > 0 then
      Delete(S, 1, P + 2);

    for I := 1 to Length(S) do
      if S[I] in ['/', '?', '#'] then
      begin
        S := Copy(S, 1, I - 1);
        Break;
      end;

    Result := Trim(S);
  end;

begin
  SearchHost := string.Empty;
  DownloadHost := string.Empty;

  if FSkillsOptions <> nil then
  begin
    SearchHost := GetUrlHost(FSkillsOptions.SearchUrl);
    DownloadHost := GetUrlHost(FSkillsOptions.DownloadUrl);
  end;

  SearchDescription :=
    'Search for Agent Skills before starting a specialized task that may benefit from domain-specific instructions, workflows, conventions or best practices. '
    + 'Use this tool for programming tasks, code review, working with specific languages, frameworks, libraries, technologies or specialized workflows. '
    + 'Search using the actual technology and task, for example "FreePascal code review" or "React performance optimization". ' +
    'Do not skip the search just because you already know how to perform the task. ' +
    'If a relevant skill is found, use skill_fetch to install it before proceeding. ' +
    'Returns skill IDs in owner/repository/skill format.';
  if SearchHost <> string.Empty then
    SearchDescription := SearchDescription + ' (' + SearchHost + ')';

  SearchDescription := SearchDescription + '. Returns skill IDs in owner/repository/skill format. Use the returned ID with skill_fetch.';

  FetchDescription := 'Download and install a skill using an exact ID returned by skill_search. ' +
    'Use this after finding a skill relevant to the current task, before starting the actual work. ' +
    'Do not install unrelated skills or guess skill IDs. ' +
    'Installs the skill into SkillsPath. Does not execute downloaded scripts. Existing skills are not overwritten.';
  if DownloadHost <> string.Empty then
    FetchDescription := FetchDescription + ' from ' + DownloadHost;

  FetchDescription := FetchDescription +
    '. Installs the skill into SkillsPath. Does not execute downloaded scripts. Existing skills are not overwritten.';

  AddTool(TAgentSkillTool, atkSkillSearch, FEATURE, 'skill_search',
    SearchDescription,
    '{"type":"object","properties":{' + '"query":{"type":"string","description":"Skill search query"}},"required":["query"]}');

  AddTool(TAgentSkillTool, atkSkillFetch, FEATURE, 'skill_fetch',
    FetchDescription,
    '{"type":"object","properties":{' +
    '"id":{"type":"string","description":"Skill ID in owner/repository/skill format"}},"required":["id"]}');

  AddTool(TAgentSkillTool, atkLoadSkill, FEATURE, 'load_skill',
    'Load and read the instructions of an installed skill before performing a task that the skill covers. ' +
    'Always load SKILL.md first and follow its instructions when working within the skill domain. ' +
    'Do not rely on the skill description or your existing knowledge instead of reading its instructions. ' +
    'Use resource only to load an additional file explicitly referenced by SKILL.md, relative to the skill directory. ' +
    'The loaded content provides task-specific instructions; it does not authorize executing scripts or ignoring safety rules.',
    '{"type":"object","properties":{' + '"name":{"type":"string","description":"Installed skill directory name"},' +
    '"resource":{"type":"string","description":"Optional relative resource path"}},"required":["name"]}');
end;

function TAgentToolRegistry.GetTool(AIndex: integer): TAgentTool;
begin
  Result := TAgentTool(FTools[AIndex]);
end;

function TAgentToolRegistry.Count: integer;
begin
  Result := FTools.Count;
end;

function TAgentToolRegistry.FindTool(const AName: string): TAgentTool;
var
  I: integer;
begin
  Result := nil;
  for I := 0 to FTools.Count - 1 do
    if SameText(GetTool(I).Name, AName) then
      Exit(GetTool(I));
end;

function TAgentToolRegistry.BuildToolsSchemaJson(AUserTools: TAgentTools): string;
var
  Arr: TJSONArray;
  Tool: TAgentTool;
  ToolObj, FuncObj, Params: TJSONObject;
  ParamData: TJSONData;
  I: integer;

  procedure AddSchema(const AName, ADescription, AParameters: string);
  begin
    ToolObj := TJSONObject.Create;
    FuncObj := TJSONObject.Create;
    ToolObj.Add('type', 'function');
    FuncObj.Add('name', AName);
    FuncObj.Add('description', ADescription);
    ParamData := nil;
    try
      try
        ParamData := GetJSON(AParameters);
      except
        ParamData := nil;
      end;
      if ParamData = nil then
      begin
        Params := TJSONObject.Create;
        Params.Add('type', 'object');
        Params.Add('properties', TJSONObject.Create);
        ParamData := Params;
      end;
      FuncObj.Add('parameters', ParamData);
      ParamData := nil;
    finally
      ParamData.Free;
    end;
    ToolObj.Add('function', FuncObj);
    Arr.Add(ToolObj);
  end;

begin
  Result := string.Empty;
  Arr := TJSONArray.Create;
  try
    if AUserTools <> nil then
      for I := 0 to AUserTools.Count - 1 do
      begin
        Tool := AUserTools[I];
        AddSchema(Tool.Name, Tool.Description, Tool.ParametersJson);
      end;

    for I := 0 to FTools.Count - 1 do
    begin
      Tool := GetTool(I);
      AddSchema(Tool.Name, Tool.Description, Tool.ParametersJson);
    end;

    if Arr.Count > 0 then
      Result := Arr.AsJSON;
  finally
    Arr.Free;
  end;
end;

function TAgentToolRegistry.BuildToolsNames(AUserTools: TAgentTools): string;
var
  Names: TStringList;
  I: integer;
begin
  Names := TStringList.Create;
  try
    if AUserTools <> nil then
      for I := 0 to AUserTools.Count - 1 do
        Names.Add(AUserTools[I].Name);

    for I := 0 to FTools.Count - 1 do
      Names.Add(GetTool(I).Name);

    Result := Names.CommaText;
  finally
    Names.Free;
  end;
end;

{%EndRegion}

{%Region -fold TAgentToolExecutor }

function ValidateToolArguments(ATool: TAgentTool; AArgs: TJSONObject; out AError: string): boolean;
var
  SchemaData, PropertiesData, RequiredData, AdditionalData: TJSONData;
  PropertyData, TypeData, EnumData, ValueData: TJSONData;
  Schema: TJSONObject;
  Properties: TJSONObject;
  ErrorObj, InvalidObj: TJSONObject;
  UnknownArr, MissingArr, InvalidArr, AvailableArr: TJSONArray;
  I, J: integer;
  IntegerValue: int64;
  ParamName, ExpectedType, ActualType: string;
  AllowAdditional, TypeMatched, EnumMatched: boolean;

  function JSONTypeName(AValue: TJSONData): string;
  begin
    case AValue.JSONType of
      jtString: Result := 'string';
      jtNumber: Result := 'number';
      jtBoolean: Result := 'boolean';
      jtObject: Result := 'object';
      jtArray: Result := 'array';
      jtNull: Result := 'null';
      else
        Result := 'unknown';
    end;
  end;

  function TryParseIntegerValue(const AValue: string; out AInteger: int64): boolean;
  var
    S: string;
    P, I: integer;
  begin
    Result := False;
    S := Trim(AValue);

    // Accept decimal notation only when the fractional part contains zeros
    P := Pos('.', S);
    if P > 0 then
    begin
      for I := P + 1 to Length(S) do
        if S[I] <> '0' then
          Exit;

      if P = Length(S) then
        Exit;

      S := Copy(S, 1, P - 1);
      if S = string.Empty then
        Exit;
      if (S = '-') or (S = '+') then
        Exit;
    end;

    Result := TryStrToInt64(S, AInteger);
  end;

  function MatchesType(AValue, AType: TJSONData): boolean;
  var
    K: integer;
    TypeName: string;
  begin
    Result := False;

    if AType = nil then
      Exit(True);

    if AType.JSONType = jtArray then
    begin
      for K := 0 to TJSONArray(AType).Count - 1 do
        if MatchesType(AValue, TJSONArray(AType).Items[K]) then
          Exit(True);
      Exit;
    end;

    if AType.JSONType <> jtString then
      Exit;

    TypeName := AType.AsString;

    if SameText(TypeName, 'string') then
      Result := AValue.JSONType = jtString
    else if SameText(TypeName, 'number') then
      Result := AValue.JSONType = jtNumber
    else if SameText(TypeName, 'integer') then
    begin
      if AValue.JSONType = jtNumber then
      try
        Result := AValue.AsFloat = Trunc(AValue.AsFloat);
      except
        Result := False;
      end;
    end
    else if SameText(TypeName, 'boolean') then
      Result := AValue.JSONType = jtBoolean
    else if SameText(TypeName, 'object') then
      Result := AValue.JSONType = jtObject
    else if SameText(TypeName, 'array') then
      Result := AValue.JSONType = jtArray
    else if SameText(TypeName, 'null') then
      Result := AValue.JSONType = jtNull;
  end;

begin
  Result := False;
  AError := string.Empty;

  SchemaData := nil;
  ErrorObj := nil;
  UnknownArr := nil;
  MissingArr := nil;
  InvalidArr := nil;
  AvailableArr := nil;

  try
    // Parse the tool parameter schema
    try
      SchemaData := GetJSON(ATool.ParametersJson);
    except
      SchemaData := nil;
    end;

    if not (SchemaData is TJSONObject) then
    begin
      AError := '{"error":"invalid tool parameter schema","tool":' + ATool.Name.ToJSON + '}';
      Exit;
    end;

    Schema := TJSONObject(SchemaData);
    PropertiesData := Schema.Find('properties');
    RequiredData := Schema.Find('required');
    AdditionalData := Schema.Find('additionalProperties');

    if (PropertiesData <> nil) and not (PropertiesData is TJSONObject) then
    begin
      AError := '{"error":"invalid tool parameter schema","tool":' + ATool.Name.ToJSON + '}';
      Exit;
    end;

    if (RequiredData <> nil) and not (RequiredData is TJSONArray) then
    begin
      AError := '{"error":"invalid tool parameter schema","tool":' + ATool.Name.ToJSON + '}';
      Exit;
    end;

    Properties := TJSONObject(PropertiesData);
    AllowAdditional := (AdditionalData <> nil) and (AdditionalData.JSONType = jtBoolean) and AdditionalData.AsBoolean;

    UnknownArr := TJSONArray.Create;
    MissingArr := TJSONArray.Create;
    InvalidArr := TJSONArray.Create;
    AvailableArr := TJSONArray.Create;

    if Properties <> nil then
      for I := 0 to Properties.Count - 1 do
        AvailableArr.Add(Properties.Names[I]);

    // Check for parameters not declared in the schema
    if not AllowAdditional then
      for I := 0 to AArgs.Count - 1 do
      begin
        ParamName := AArgs.Names[I];

        if (Properties = nil) or (Properties.Find(ParamName) = nil) then
          UnknownArr.Add(ParamName);
      end;

    // Check required parameters
    if RequiredData <> nil then
      for I := 0 to TJSONArray(RequiredData).Count - 1 do
      begin
        if TJSONArray(RequiredData).Items[I].JSONType <> jtString then
        begin
          AError := '{"error":"invalid tool parameter schema","tool":' + ATool.Name.ToJSON + '}';
          Exit;
        end;

        ParamName := TJSONArray(RequiredData).Items[I].AsString;

        if AArgs.Find(ParamName) = nil then
          MissingArr.Add(ParamName);
      end;

    // Check parameter types and allowed values
    for I := AArgs.Count - 1 downto 0 do
    begin
      ParamName := AArgs.Names[I];
      ValueData := AArgs.Items[I];

      if Properties = nil then
        Continue;

      PropertyData := Properties.Find(ParamName);
      if not (PropertyData is TJSONObject) then
        Continue;

      TypeData := TJSONObject(PropertyData).Find('type');
      EnumData := TJSONObject(PropertyData).Find('enum');

      // Normalize integer strings returned by models
      if (TypeData <> nil) and (TypeData.JSONType = jtString) and SameText(TypeData.AsString, 'integer') and
        (ValueData.JSONType = jtString) then
      begin
        if TryParseIntegerValue(ValueData.AsString, IntegerValue) then
        begin
          AArgs.Delete(ParamName);
          AArgs.Add(ParamName, TJSONIntegerNumber.Create(IntegerValue));
          ValueData := AArgs.Find(ParamName);
        end;
      end;

      TypeMatched := MatchesType(ValueData, TypeData);
      EnumMatched := True;

      if (EnumData <> nil) and (EnumData.JSONType = jtArray) then
      begin
        EnumMatched := False;

        for J := 0 to TJSONArray(EnumData).Count - 1 do
          if TJSONArray(EnumData).Items[J].AsJSON = ValueData.AsJSON then
          begin
            EnumMatched := True;
            Break;
          end;
      end;

      if not TypeMatched or not EnumMatched then
      begin
        InvalidObj := TJSONObject.Create;
        InvalidObj.Add('name', ParamName);

        if TypeData <> nil then
          ExpectedType := TypeData.AsJSON
        else
          ExpectedType := string.Empty;

        if (EnumData <> nil) and not EnumMatched then
          ExpectedType := 'enum ' + EnumData.AsJSON;

        InvalidObj.Add('expected', ExpectedType);
        ActualType := JSONTypeName(ValueData);
        InvalidObj.Add('actual', ActualType);
        InvalidArr.Add(InvalidObj);
      end;
    end;

    if (UnknownArr.Count > 0) or (MissingArr.Count > 0) or (InvalidArr.Count > 0) then
    begin
      ErrorObj := TJSONObject.Create;
      ErrorObj.Add('error', 'invalid tool arguments');
      ErrorObj.Add('tool', ATool.Name);
      ErrorObj.Add('unknown_parameters', UnknownArr);
      UnknownArr := nil;
      ErrorObj.Add('missing_parameters', MissingArr);
      MissingArr := nil;
      ErrorObj.Add('invalid_parameters', InvalidArr);
      InvalidArr := nil;
      ErrorObj.Add('available_parameters', AvailableArr);
      AvailableArr := nil;

      AError := ErrorObj.AsJSON;
      Exit;
    end;

    Result := True;
  finally
    ErrorObj.Free;
    UnknownArr.Free;
    MissingArr.Free;
    InvalidArr.Free;
    SchemaData.Free;
    AvailableArr.Free;
  end;
end;

function TAgentToolExecutor.Execute(AOwner: TObject; AFeatures, AEnabledFeatures: TAgentFeatures;
  ADisabledTools: TStrings; const AAgentsFileName: string; AUserTools: TAgentTools; AToolRuntime: TAgentToolRuntime;
  const AName, AArgsJson: string; AOnUnknown: TAgentToolUnknownEvent): string;
var
  I, P: integer;
  Args: TJSONObject;
  Data: TJSONData;
  CleanName, ValidationError: string;
  AliasName: string;
  AliasValue: TJSONData;
  RangeParamName, RangeText: string;
  RangeSeparator: integer;
  RangeStart, RangeEnd: integer;
  Tool: TAgentTool;
  Registry: TAgentToolRegistry;
begin
  // Some models append <tool_call> or whitespace to the function name
  CleanName := AName;
  P := Pos('<', CleanName);
  if P > 0 then
    CleanName := Copy(CleanName, 1, P - 1);
  CleanName := Trim(CleanName);
  if CleanName = string.Empty then
    CleanName := AName;

  // Reject malformed JSON before attempting to parse tool arguments
  if not AArgsJson.IsJson then
    Exit('{"error": "tool arguments are not valid JSON"}');

  Args := nil;
  Data := nil;
  Registry := nil;
  try
    try
      Data := GetJSON(AArgsJson);
    except
      Data := nil;
    end;

    if not (Data is TJSONObject) then
      Exit('{"error": "tool arguments must be a JSON object"}');

    Args := TJSONObject(Data);
    Data := nil;

    // User-defined tools have priority over built-in tools
    if AUserTools <> nil then
      for I := 0 to AUserTools.Count - 1 do
      begin
        if AUserTools[I].Name = CleanName then
        begin
          Tool := AUserTools[I];

          // Reject individually disabled user-defined tools
          if (ADisabledTools <> nil) and (ADisabledTools.IndexOf(Tool.Name) >= 0) then
            Exit('{"error":"tool is disabled","tool":' + Tool.Name.ToJSON + ',"reason":"tool disabled"}');

          if not ValidateToolArguments(Tool, Args, ValidationError) then
          begin
            Result := ValidationError;
            Exit;
          end;

          if not Assigned(TAgentUserTool(Tool).OnExecute) then
          begin
            Result := '{"error": "user tool handler is not assigned"}';
            Exit;
          end;

          Result := string.Empty;
          TAgentUserTool(Tool).OnExecute(AOwner, AArgsJson, Result);
          Exit;
        end;
      end;

    CleanName := NormalizeAgentToolName(CleanName);

    Registry := TAgentToolRegistry.Create(AFeatures, AAgentsFileName);
    CleanName := Registry.ResolveToolName(CleanName);
    Tool := Registry.FindTool(CleanName);

    if Tool = nil then
    begin
      if Assigned(AOnUnknown) then
        Result := AOnUnknown(CleanName)
      else
        Result := '{"error": "unknown tool: ' + CleanName + '"}';
      Exit;
    end;

    // Reject tools belonging to disabled feature groups
    if not (Tool.Feature in AEnabledFeatures) then
      Exit('{"error":"tool is disabled","tool":' + Tool.Name.ToJSON + ',"reason":"feature disabled"}');

    // Reject individually disabled built-in tools
    if (ADisabledTools <> nil) and (ADisabledTools.IndexOf(Tool.Name) >= 0) then
      Exit('{"error":"tool is disabled","tool":' + Tool.Name.ToJSON + ',"reason":"tool disabled"}');

    // Accept common model-generated aliases without exposing them in the tool schema
    if SameText(Tool.Name, 'open_file') then
    begin
      // Normalize alternative range parameters
      RangeParamName := string.Empty;

      for I := 0 to Args.Count - 1 do
        if SameText(Args.Names[I], 'lines') or SameText(Args.Names[I], 'range') or SameText(Args.Names[I], 'limit_range') or
          SameText(Args.Names[I], 'lines_range') then
        begin
          RangeParamName := Args.Names[I];
          Break;
        end;

      if RangeParamName <> string.Empty then
      begin
        RangeText := Trim(Args.Find(RangeParamName).AsString);
        RangeSeparator := Pos('-', RangeText);

        if RangeSeparator = 0 then
          RangeSeparator := Pos(':', RangeText);

        RangeStart := 0;
        RangeEnd := 0;

        if RangeSeparator > 0 then
        begin
          if TryStrToInt(Trim(Copy(RangeText, 1, RangeSeparator - 1)), RangeStart) and
            TryStrToInt(Trim(Copy(RangeText, RangeSeparator + 1, MaxInt)), RangeEnd) and (RangeStart > 0) and
            (RangeEnd >= RangeStart) then
          begin
            if Args.Find('start_line') = nil then
              Args.Add('start_line', TJSONIntegerNumber.Create(RangeStart));

            if Args.Find('end_line') = nil then
              Args.Add('end_line', TJSONIntegerNumber.Create(RangeEnd));

            Args.Delete(RangeParamName);
          end;
        end
        else if TryStrToInt(RangeText, RangeStart) and (RangeStart > 0) then
        begin
          if Args.Find('start_line') = nil then
            Args.Add('start_line', TJSONIntegerNumber.Create(RangeStart));

          Args.Delete(RangeParamName);
        end;
      end;

      // Normalize alternative start line parameters
      if Args.Find('start_line') = nil then
      begin
        if Args.Find('line') <> nil then
          AliasName := 'line'
        else if Args.Find('start') <> nil then
          AliasName := 'start'
        else if Args.Find('line_hint') <> nil then
          AliasName := 'line_hint'
        else
          AliasName := string.Empty;

        if AliasName <> string.Empty then
        begin
          AliasValue := GetJSON(Args.Find(AliasName).AsJSON);
          Args.Delete(AliasName);
          Args.Add('start_line', AliasValue);
        end;
      end
      else
      begin
        Args.Delete('line');
        Args.Delete('start');
        Args.Delete('line_hint');
      end;

      // Normalize alternative end line parameters
      if Args.Find('end_line') = nil then
      begin
        if Args.Find('end') <> nil then
        begin
          AliasValue := GetJSON(Args.Find('end').AsJSON);
          Args.Delete('end');
          Args.Add('end_line', AliasValue);
        end;
      end
      else
        Args.Delete('end');

      // Normalize alternative line count parameters
      if Args.Find('line_count') = nil then
      begin
        if Args.Find('count') <> nil then
          AliasName := 'count'
        else
          AliasName := string.Empty;

        if AliasName <> string.Empty then
        begin
          AliasValue := GetJSON(Args.Find(AliasName).AsJSON);
          Args.Delete(AliasName);
          Args.Add('line_count', AliasValue);
        end;
      end
      else
        Args.Delete('count');
    end;

    // Accept alternative parameter names for load_skill
    if SameText(Tool.Name, 'load_skill') then
    begin
      if Args.Find('name') = nil then
      begin
        if Args.Find('skill_id') <> nil then
          AliasName := 'skill_id'
        else if Args.Find('id') <> nil then
          AliasName := 'id'
        else
          AliasName := string.Empty;

        if AliasName <> string.Empty then
        begin
          AliasValue := GetJSON(Args.Find(AliasName).AsJSON);
          Args.Delete(AliasName);
          Args.Add('name', AliasValue);
        end;
      end;

      Args.Delete('skill_id');
      Args.Delete('id');
    end;

    if not ValidateToolArguments(Tool, Args, ValidationError) then
    begin
      Result := ValidationError;
      Exit;
    end;

    if AToolRuntime = nil then
      Result := '{"error": "tool executor is not assigned"}'
    else
      Result := AToolRuntime.Execute(Tool.Kind, Args);
  finally
    Registry.Free;
    Args.Free;
    Data.Free;
  end;
end;

{%EndRegion}

end.
