//-----------------------------------------------------------------------------------
//  OllamaKit Package © 2026 by Alexander Tverskoy
//  Licensed under the MIT License
//  You may obtain a copy of the License at https://opensource.org/licenses/MIT
//-----------------------------------------------------------------------------------

unit AgentConfig;

{$mode objfpc}{$H+}

interface

uses
  Classes,
  SysUtils,
  TypInfo,
  LazUTF8,
  OllamaAgent,
  OllamaManager,
  TermManager,
  OllamaUtils,
  OllamaConsts,
  StringHelper;

// Returns short help text with essential commands and help topics
function FormatShortHelp: string;

// Returns help text for a specific topic
function FormatHelpSection(const ASection: string): string;

// Returns detailed help for a specific command or property, empty when not found
function FormatDetailedHelp(const AName: string): string;

// Returns help text for Ollama server management commands
function FormatOllamaHelp: string;

// Returns multi-line list of current agent settings
function FormatAgentConfig(AAgent: TCustomOllamaAgent; ATermManager: TCustomTermManager; AColors: boolean = False): string;

// Queries OllamaManager for available models, returns formatted list
function FormatModelsList(AAgent: TCustomOllamaAgent; out AError: string): string;

// Checks whether a property name or alias is supported
function IsAgentProperty(const AName: string): boolean;

// Returns value of property, False with AError on unknown name or nil agent
function GetAgentProperty(AAgent: TCustomOllamaAgent; const AName: string; out AValue, AError: string): boolean;

// Sets property, False with AError on invalid name, value or nil agent
function SetAgentProperty(AAgent: TCustomOllamaAgent; const AName, AValue: string; out AError: string): boolean;

// Returns value of a terminal property, False with AError on unknown name
function GetTermProperty(ATermManager: TCustomTermManager; const AName: string; out AValue, AError: string): boolean;

// Sets a terminal property, False with AError on invalid name or value
function SetTermProperty(ATermManager: TCustomTermManager; const AName, AValue: string; out AError: string): boolean;

implementation

type
  // Supported agent property types
  TAgentPropertyKind = (apkString, apkInteger, apkBoolean, apkFeatureSet, apkText, apkHostList, apkThinkMode);

  TAgentPropertyInfo = record
    Name: string;
    Aliases: string;
    Kind: TAgentPropertyKind;
    // True when the property is not stored in the settings file
    Runtime: boolean;
  end;

  {%Region -fold Const}

const
  // Short display names for tool features, index must match TAgentFeature
  FEATURE_SHORT: array[TAgentFeature] of string = (
    'filetools', 'exec', 'git', 'interactive', 'finish', 'web', 'planning', 'skills'
    );

  // Comma separated aliases for each tool, empty when no alias exists
  FEATURE_ALIASES: array[TAgentFeature] of string = (
    'file,files', 'execcommand,shell,command', '', 'ask', '', 'webtools', 'plan', 'skill'
    );

  PROPERTIES: array[0..44] of TAgentPropertyInfo = (
    // OllamaManager settings, saved
    (Name: 'baseurl'; Aliases: 'url,ollama.url'; Kind: apkString; Runtime: False),
    (Name: 'keepalive'; Aliases: 'ollama.keepalive'; Kind: apkInteger; Runtime: False),
    (Name: 'connectiontimeout'; Aliases: 'ollama.connectiontimeout'; Kind: apkInteger; Runtime: False),
    (Name: 'requesttimeout'; Aliases: 'ollama.timeout,requesttimeout'; Kind: apkInteger; Runtime: False),
    (Name: 'pulltimeout'; Aliases: 'ollama.pulltimeout'; Kind: apkInteger; Runtime: False),
    (Name: 'modeltimeout'; Aliases: 'ollama.modeltimeout'; Kind: apkInteger; Runtime: False),
    // OllamaManager runtime-only
    (Name: 'numctx'; Aliases: 'context,ollama.numctx'; Kind: apkInteger; Runtime: True),
    (Name: 'active'; Aliases: 'ollama.active'; Kind: apkBoolean; Runtime: True),
    // OllamaAgent settings, saved
    (Name: 'model'; Aliases: 'modelname'; Kind: apkString; Runtime: False),
    (Name: 'systemprompt'; Aliases: 'prompt,sysprompt'; Kind: apkText; Runtime: False),
    (Name: 'maxsteps'; Aliases: 'steps'; Kind: apkInteger; Runtime: False),
    (Name: 'maxplanrequests'; Aliases: 'planrequests'; Kind: apkInteger; Runtime: False),
    (Name: 'streaming'; Aliases: ''; Kind: apkBoolean; Runtime: False),
    (Name: 'think'; Aliases: 'thinkmode'; Kind: apkThinkMode; Runtime: False),
    (Name: 'tools'; Aliases: 'enabledtools'; Kind: apkFeatureSet; Runtime: False),
    (Name: 'rootpath'; Aliases: 'root'; Kind: apkString; Runtime: False),
    (Name: 'keephistory'; Aliases: 'persist'; Kind: apkBoolean; Runtime: False),
    (Name: 'log'; Aliases: ''; Kind: apkBoolean; Runtime: False),
    (Name: 'logtoolresult'; Aliases: ''; Kind: apkBoolean; Runtime: False),
    (Name: 'loadagentsmd'; Aliases: ''; Kind: apkBoolean; Runtime: False),
    (Name: 'agentsfilename'; Aliases: ''; Kind: apkString; Runtime: False),
    (Name: 'allowaccesstosystem'; Aliases: ''; Kind: apkBoolean; Runtime: False),
    (Name: 'blocksensitivefiles'; Aliases: ''; Kind: apkBoolean; Runtime: False),
    (Name: 'execcommandtimeout'; Aliases: 'agent.execcommandtimeout'; Kind: apkInteger; Runtime: False),
    (Name: 'maxtooloutputbytes'; Aliases: ''; Kind: apkInteger; Runtime: False),
    (Name: 'previewlimit'; Aliases: ''; Kind: apkInteger; Runtime: False),
    (Name: 'contextstrategy'; Aliases: 'contextmode'; Kind: apkString; Runtime: False),
    (Name: 'contextreserve'; Aliases: ''; Kind: apkInteger; Runtime: False),
    (Name: 'defaultproject'; Aliases: ''; Kind: apkString; Runtime: False),
    (Name: 'defaultchat'; Aliases: ''; Kind: apkString; Runtime: False),
    // Web options, saved
    (Name: 'web.searchurl'; Aliases: 'searchurl'; Kind: apkString; Runtime: False),
    (Name: 'web.useragent'; Aliases: 'useragent'; Kind: apkString; Runtime: False),
    (Name: 'web.timeout'; Aliases: 'web.requesttimeout'; Kind: apkInteger; Runtime: False),
    (Name: 'web.maxbytes'; Aliases: 'web.maxresponsebytes'; Kind: apkInteger; Runtime: False),
    (Name: 'web.striphtml'; Aliases: ''; Kind: apkBoolean; Runtime: False),
    (Name: 'web.blocklocalhost'; Aliases: ''; Kind: apkBoolean; Runtime: False),
    (Name: 'web.blockprivateips'; Aliases: ''; Kind: apkBoolean; Runtime: False),
    (Name: 'web.allowedhosts'; Aliases: 'allowedhosts'; Kind: apkHostList; Runtime: False),
    // Skills options, saved
    (Name: 'skills.searchurl'; Aliases: 'skills.search'; Kind: apkString; Runtime: False),
    (Name: 'skills.downloadurl'; Aliases: 'skills.download'; Kind: apkString; Runtime: False),
    (Name: 'skills.useragent'; Aliases: ''; Kind: apkString; Runtime: False),
    (Name: 'skills.timeout'; Aliases: 'skills.requesttimeout'; Kind: apkInteger; Runtime: False),
    (Name: 'skills.maxbytes'; Aliases: 'skills.maxresponsebytes'; Kind: apkInteger; Runtime: False),
    (Name: 'skills.searchlimit'; Aliases: ''; Kind: apkInteger; Runtime: False),
    (Name: 'skills.detailedsearch'; Aliases: ''; Kind: apkBoolean; Runtime: False)
    );

const
  CONSOLE_COLUMN_COUNT = 2;
  CONSOLE_FORMAT_WIDTH = 120;
  CONSOLE_COLUMN_GAP = 0;
  CONSOLE_NAME_WIDTH = 20;

  {%EndRegion}

  {%Region -fold TModelListCollector}

type
  // Collects models and error events from OllamaManager on the main thread
  TModelListCollector = class
  public
    Models: TStringList;
    Done: boolean;
    Success: boolean;
    ErrorMsg: string;
    procedure OnConnected(Sender: TObject);
    procedure OnError(Sender: TObject; Kind: TOllamaErrorKind; const ModelName, Msg: string);
  end;

procedure TModelListCollector.OnConnected(Sender: TObject);
begin
  Success := True;
  Done := True;
end;

procedure TModelListCollector.OnError(Sender: TObject; Kind: TOllamaErrorKind; const ModelName, Msg: string);
begin
  if Kind = oekNone then
    Exit;
  ErrorMsg := Msg;
  Success := False;
  Done := True;
end;

{%EndRegion}

{%Region -fold TConsoleTextFormatter}

type
  // Formats console rows into two columns
  TConsoleTextFormatter = class
  private
    FLines: TStringList;
    FWidth: integer;
    FLeftName: string;
    FLeftValue: string;
    FLeftSeparator: string;
    FHasLeft: boolean;
    procedure FlushRow(const ARightName, ARightValue, ARightSeparator: string);
    procedure WrapCell(const AText: string; AWidth: integer; ALines: TStrings);
  public
    constructor Create(AWidth: integer = CONSOLE_FORMAT_WIDTH);
    destructor Destroy; override;
    procedure AddRow(const AName, AValue: string; const ASeparator: string = '  ');
    procedure AddFullLine(const AText: string);
    procedure AddHeader(const AText: string);
    procedure AddBlankLine;
    procedure Finish;
    property Lines: TStringList read FLines;
  end;

constructor TConsoleTextFormatter.Create(AWidth: integer);
begin
  inherited Create;
  FLines := TStringList.Create;
  FHasLeft := False;
  FWidth := AWidth;
  if FWidth < 60 then
    FWidth := 60;
end;

destructor TConsoleTextFormatter.Destroy;
begin
  FLines.Free;
  inherited Destroy;
end;

// Wraps a cell without splitting words when possible
procedure TConsoleTextFormatter.WrapCell(const AText: string; AWidth: integer; ALines: TStrings);
var
  SourceLines: TStringList;
  S, WordText, CurrentLine: string;
  I, J: integer;
begin
  ALines.Clear;
  SourceLines := TStringList.Create;
  try
    SourceLines.Text := AText;

    for I := 0 to SourceLines.Count - 1 do
    begin
      S := Trim(SourceLines[I]);
      CurrentLine := string.Empty;

      while S <> string.Empty do
      begin
        J := Pos(' ', S);
        if J = 0 then
        begin
          WordText := S;
          S := string.Empty;
        end
        else
        begin
          WordText := Copy(S, 1, J - 1);
          Delete(S, 1, J);
          S := TrimLeft(S);
        end;

        if WordText = string.Empty then
          Continue;

        if CurrentLine = string.Empty then
          CurrentLine := WordText
        else if UTF8Length(CurrentLine) + UTF8Length(WordText) + 1 <= AWidth then
          CurrentLine := CurrentLine + ' ' + WordText
        else
        begin
          ALines.Add(CurrentLine);
          CurrentLine := WordText;
        end;

        // Split long words by UTF-8 characters
        while UTF8Length(CurrentLine) > AWidth do
        begin
          ALines.Add(UTF8Copy(CurrentLine, 1, AWidth));
          UTF8Delete(CurrentLine, 1, AWidth);
        end;
      end;

      if CurrentLine <> string.Empty then
        ALines.Add(CurrentLine)
      else
        ALines.Add(string.Empty);
    end;

    if ALines.Count = 0 then
      ALines.Add(string.Empty);
  finally
    SourceLines.Free;
  end;
end;

// Writes the pending row and the optional second column
procedure TConsoleTextFormatter.FlushRow(const ARightName, ARightValue, ARightSeparator: string);
var
  LeftLines, RightLines: TStringList;
  LeftText, RightText: string;
  LeftWidth, RightWidth, I, Count: integer;
  ColumnCount: integer;

// Formats a cell with an aligned name and wrapped value
  procedure FormatCell(const AName, AValue, ASeparator: string; AWidth: integer; ALines: TStrings);
  var
    NameText, Prefix: string;
    ValueWidth, J: integer;
  begin
    NameText := AName;

    if NameText = string.Empty then
      Prefix := '  '
    else
    begin
      // Close the key marker before adding alignment spaces
      Prefix := '  `' + NameText + '`';
      while UTF8Length(Prefix) < CONSOLE_NAME_WIDTH + 4 do
        Prefix := Prefix + ' ';
    end;
    Prefix := Prefix + ASeparator;

    ValueWidth := AWidth - UTF8Length(Prefix);
    if ValueWidth < 1 then
      ValueWidth := 1;

    WrapCell(AValue, ValueWidth, ALines);

    // Continuation lines align with the value
    for J := ALines.Count - 1 downto 1 do
      ALines[J] := StringOfChar(' ', UTF8Length(Prefix)) + ALines[J];

    if ALines.Count > 0 then
      ALines[0] := Prefix + ALines[0];
  end;

  // Appends wrapped lines to the formatter output
  procedure AppendLines(ALines: TStrings);
  var
    J: integer;
  begin
    for J := 0 to ALines.Count - 1 do
      FLines.Add(ALines[J]);
  end;

begin
  if not FHasLeft then
    Exit;

  LeftLines := TStringList.Create;
  RightLines := TStringList.Create;
  try
    ColumnCount := CONSOLE_COLUMN_COUNT;
    if ColumnCount = 1 then
    begin
      FormatCell(FLeftName, FLeftValue, FLeftSeparator, FWidth, LeftLines);
      AppendLines(LeftLines);

      if (ARightName <> string.Empty) or (ARightValue <> string.Empty) then
      begin
        FormatCell(ARightName, ARightValue, ARightSeparator, FWidth, RightLines);
        AppendLines(RightLines);
      end;
    end
    else
    begin
      LeftWidth := (FWidth - CONSOLE_COLUMN_GAP) div 2;
      RightWidth := FWidth - LeftWidth - CONSOLE_COLUMN_GAP;

      FormatCell(FLeftName, FLeftValue, FLeftSeparator, LeftWidth, LeftLines);

      if (ARightName <> string.Empty) or (ARightValue <> string.Empty) then
        FormatCell(ARightName, ARightValue, ARightSeparator, RightWidth, RightLines);

      Count := LeftLines.Count;
      if RightLines.Count > Count then
        Count := RightLines.Count;

      for I := 0 to Count - 1 do
      begin
        if I < LeftLines.Count then
          LeftText := LeftLines[I]
        else
          LeftText := string.Empty;

        if (ARightName <> string.Empty) or (ARightValue <> string.Empty) then
        begin
          while UTF8Length(LeftText) < LeftWidth do
            LeftText := LeftText + ' ';

          if I < RightLines.Count then
            RightText := RightLines[I]
          else
            RightText := string.Empty;

          FLines.Add(LeftText + StringOfChar(' ', CONSOLE_COLUMN_GAP) + RightText);
        end
        else
          FLines.Add(LeftText);
      end;
    end;
  finally
    LeftLines.Free;
    RightLines.Free;
  end;

  FLeftName := string.Empty;
  FLeftValue := string.Empty;
  FLeftSeparator := string.Empty;
  FHasLeft := False;
end;

// Adds a row and buffers it until the next row arrives
procedure TConsoleTextFormatter.AddRow(const AName, AValue: string; const ASeparator: string);
var
  ValueLines: TStringList;
  Prefix: string;
  ValueWidth, I: integer;
begin
  // Long keys and multiline values use the full console width
  if (UTF8Length(AName) > CONSOLE_NAME_WIDTH) or (((Pos(#10, AValue) > 0) or (Pos(#13, AValue) > 0)) and
    (UTF8Length(AValue) > CONSOLE_FORMAT_WIDTH)) then
  begin
    Finish;
    ValueLines := TStringList.Create;
    try
      Prefix := '  `' + AName + '`';
      while UTF8Length(Prefix) < CONSOLE_NAME_WIDTH + 4 do
        Prefix := Prefix + ' ';
      Prefix := Prefix + ASeparator;

      if (Pos(#10, AValue) > 0) or (Pos(#13, AValue) > 0) then
        ValueLines.Text := AValue
      else
      begin
        ValueWidth := FWidth - UTF8Length(Prefix);
        if ValueWidth < 1 then
          ValueWidth := 1;
        WrapCell(AValue, ValueWidth, ValueLines);
      end;

      if ValueLines.Count > 0 then
        AddFullLine(Prefix + ValueLines[0])
      else
        AddFullLine(Prefix);

      // Align continuation lines with the first value character
      ValueWidth := UTF8Length(Prefix);
      for I := 1 to ValueLines.Count - 1 do
        AddFullLine(StringOfChar(' ', ValueWidth) + ValueLines[I]);
    finally
      ValueLines.Free;
    end;
    Exit;
  end;

  if not FHasLeft then
  begin
    FLeftName := AName;
    FLeftValue := AValue;
    FLeftSeparator := ASeparator;
    FHasLeft := True;
  end
  else
    FlushRow(AName, AValue, ASeparator);
end;

// Adds text across the full console width
procedure TConsoleTextFormatter.AddFullLine(const AText: string);
var
  Parts: TStringList;
  I: integer;
begin
  Finish;

  Parts := TStringList.Create;
  try
    Parts.Text := AText;
    if (Parts.Count = 1) and (Parts[0] = string.Empty) then
      FLines.Add(string.Empty)
    else
      for I := 0 to Parts.Count - 1 do
        FLines.Add(Parts[I]);
  finally
    Parts.Free;
  end;
end;

// Adds a section header across the full width
procedure TConsoleTextFormatter.AddHeader(const AText: string);
begin
  Finish;
  if FLines.Count > 0 then
    AddBlankLine;
  FLines.Add('# ' + AText);
end;

// Adds a blank line after flushing the pending row
procedure TConsoleTextFormatter.AddBlankLine;
begin
  Finish;
  if (FLines.Count > 0) and (FLines[FLines.Count - 1] <> string.Empty) then
    FLines.Add(string.Empty);
end;

// Writes the last unpaired row
procedure TConsoleTextFormatter.Finish;
begin
  if FHasLeft then
    FlushRow(string.Empty, string.Empty, string.Empty);
end;

{%EndRegion}

// Looks up canonical property name by primary name or alias
function FindProperty(const AName: string; out ACanonical: string): boolean;
var
  I: integer;
  LowName, Alias: string;
begin
  Result := False;
  ACanonical := '';
  LowName := LowerCase(Trim(AName));
  if LowName = '' then
    Exit;
  for I := Low(PROPERTIES) to High(PROPERTIES) do
  begin
    if LowerCase(PROPERTIES[I].Name) = LowName then
    begin
      ACanonical := PROPERTIES[I].Name;
      Exit(True);
    end;
    if PROPERTIES[I].Aliases <> '' then
    begin
      Alias := ',' + LowerCase(PROPERTIES[I].Aliases) + ',';
      if Pos(',' + LowName + ',', Alias) > 0 then
      begin
        ACanonical := PROPERTIES[I].Name;
        Exit(True);
      end;
    end;
  end;
end;

// Returns the localized description for a registered property
function GetPropertyDescription(const AName: string): string;
begin
  if AName = 'baseurl' then
    Result := rsAgentConfig_PropBaseUrlDesc
  else if AName = 'keepalive' then
    Result := rsAgentConfig_PropKeepAliveDesc
  else if AName = 'connectiontimeout' then
    Result := rsAgentConfig_PropConnectionTimeoutDesc
  else if AName = 'requesttimeout' then
    Result := rsAgentConfig_PropRequestTimeoutDesc
  else if AName = 'pulltimeout' then
    Result := rsAgentConfig_PropPullTimeoutDesc
  else if AName = 'modeltimeout' then
    Result := rsAgentConfig_PropModelTimeoutDesc
  else if AName = 'numctx' then
    Result := rsAgentConfig_PropNumCtxDesc
  else if AName = 'active' then
    Result := rsAgentConfig_PropActiveDesc
  else if AName = 'model' then
    Result := rsAgentConfig_PropModelDesc
  else if AName = 'systemprompt' then
    Result := rsAgentConfig_PropSystemPromptDesc
  else if AName = 'defaultproject' then
    Result := rsAgentConfig_PropDefaultProjectDesc
  else if AName = 'defaultchat' then
    Result := rsAgentConfig_PropDefaultChatDesc
  else if AName = 'maxsteps' then
    Result := rsAgentConfig_PropMaxStepsDesc
  else if AName = 'maxplanrequests' then
    Result := rsAgentConfig_PropMaxPlanRequestsDesc
  else if AName = 'streaming' then
    Result := rsAgentConfig_PropStreamingDesc
  else if AName = 'think' then
    Result := rsAgentConfig_PropThinkDesc
  else if AName = 'tools' then
    Result := rsAgentConfig_PropToolsDesc
  else if AName = 'rootpath' then
    Result := rsAgentConfig_PropRootPathDesc
  else if AName = 'keephistory' then
    Result := rsAgentConfig_PropKeepHistoryDesc
  else if AName = 'log' then
    Result := rsAgentConfig_PropLogDesc
  else if AName = 'logtoolresult' then
    Result := rsAgentConfig_PropLogToolResultDesc
  else if AName = 'loadagentsmd' then
    Result := rsAgentConfig_PropLoadAgentsMdDesc
  else if AName = 'agentsfilename' then
    Result := rsAgentConfig_PropAgentsFileNameDesc
  else if AName = 'allowaccesstosystem' then
    Result := rsAgentConfig_PropAllowAccessToSystemDesc
  else if AName = 'blocksensitivefiles' then
    Result := rsAgentConfig_PropBlockSensitiveFilesDesc
  else if AName = 'execcommandtimeout' then
    Result := rsAgentConfig_PropExecCommandTimeoutDesc
  else if AName = 'maxtooloutputbytes' then
    Result := rsAgentConfig_PropMaxToolOutputBytesDesc
  else if AName = 'previewlimit' then
    Result := rsAgentConfig_PropPreviewLimitDesc
  else if AName = 'web.searchurl' then
    Result := rsAgentConfig_PropWebSearchUrlDesc
  else if AName = 'web.useragent' then
    Result := rsAgentConfig_PropWebUserAgentDesc
  else if AName = 'web.timeout' then
    Result := rsAgentConfig_PropWebTimeoutDesc
  else if AName = 'web.maxbytes' then
    Result := rsAgentConfig_PropWebMaxBytesDesc
  else if AName = 'web.striphtml' then
    Result := rsAgentConfig_PropWebStripHtmlDesc
  else if AName = 'web.blocklocalhost' then
    Result := rsAgentConfig_PropWebBlockLocalhostDesc
  else if AName = 'web.blockprivateips' then
    Result := rsAgentConfig_PropWebBlockPrivateIPsDesc
  else if AName = 'web.allowedhosts' then
    Result := rsAgentConfig_PropWebAllowedHostsDesc
  else if AName = 'skills.searchurl' then
    Result := rsAgentConfig_PropSkillsSearchUrlDesc
  else if AName = 'skills.downloadurl' then
    Result := rsAgentConfig_PropSkillsDownloadUrlDesc
  else if AName = 'skills.useragent' then
    Result := rsAgentConfig_PropSkillsUserAgentDesc
  else if AName = 'skills.timeout' then
    Result := rsAgentConfig_PropSkillsTimeoutDesc
  else if AName = 'skills.maxbytes' then
    Result := rsAgentConfig_PropSkillsMaxBytesDesc
  else if AName = 'skills.searchlimit' then
    Result := rsAgentConfig_PropSkillsSearchLimitDesc
  else if AName = 'skills.detailedsearch' then
    Result := rsAgentConfig_PropSkillsDetailedSearchDesc
  else
    Result := '';
end;

// Parses on/off, true/false, yes/no, 1/0 to boolean
function ParseBoolValue(const AValue: string; out AResult: boolean): boolean;
var
  V: string;
begin
  V := LowerCase(Trim(AValue));
  if (V = 'on') or (V = 'true') or (V = 'yes') or (V = '1') then
  begin
    AResult := True;
    Result := True;
  end
  else if (V = 'off') or (V = 'false') or (V = 'no') or (V = '0') then
  begin
    AResult := False;
    Result := True;
  end
  else
    Result := False;
end;

// Formats boolean as on/off for display
function BoolToStrValue(AValue: boolean): string;
begin
  if AValue then
    Result := 'on'
  else
    Result := 'off';
end;

// Converts thinking mode to its configuration value
function ThinkModeToStr(AValue: TOllamaThinkMode): string;
begin
  case AValue of
    otmOn: Result := 'on';
    otmOff: Result := 'off';
    otmLow: Result := 'low';
    otmMedium: Result := 'medium';
    otmHigh: Result := 'high';
    else
      Result := 'default';
  end;
end;

// Parses a configuration value into a thinking mode
function ParseThinkMode(const AValue: string; out AResult: TOllamaThinkMode): boolean;
var
  V: string;
begin
  V := LowerCase(Trim(AValue));
  Result := True;

  if V = 'default' then
    AResult := otmDefault
  else if V = 'on' then
    AResult := otmOn
  else if V = 'off' then
    AResult := otmOff
  else if V = 'low' then
    AResult := otmLow
  else if V = 'medium' then
    AResult := otmMedium
  else if V = 'high' then
    AResult := otmHigh
  else
    Result := False;
end;

// Resolves a short tool name or alias to a feature, False when unknown
function FindFeature(const AName: string; out AFeature: TAgentFeature): boolean;
var
  F: TAgentFeature;
  Alias: string;
begin
  Result := False;
  AFeature := afFileTools;
  for F := Low(TAgentFeature) to High(TAgentFeature) do
  begin
    if FEATURE_SHORT[F] = AName then
    begin
      AFeature := F;
      Exit(True);
    end;
    if FEATURE_ALIASES[F] <> '' then
    begin
      Alias := ',' + FEATURE_ALIASES[F] + ',';
      if Pos(',' + AName + ',', Alias) > 0 then
      begin
        AFeature := F;
        Exit(True);
      end;
    end;
  end;
end;

// Formats tool feature set as comma separated short names
function FormatFeatures(AFeatures: TAgentFeatures): string;
var
  Parts: TStringList;
  F: TAgentFeature;
begin
  Parts := TStringList.Create;
  try
    for F := Low(TAgentFeature) to High(TAgentFeature) do
      if F in AFeatures then
        Parts.Add(FEATURE_SHORT[F]);
    if Parts.Count = 0 then
      Result := 'none'
    else
      Result := StringReplace(Parts.CommaText, ',', ', ', [rfReplaceAll]);
  finally
    Parts.Free;
  end;
end;

// Parses comma separated tool names into feature set
function ParseFeatures(const AValue: string; out AFeatures: TAgentFeatures; out AError: string): boolean;
var
  Parts: TStringList;
  I: integer;
  Name: string;
  HasNone, HasAll: boolean;
  F: TAgentFeature;
begin
  Result := False;
  AError := '';
  AFeatures := [];
  HasNone := False;
  HasAll := False;
  Parts := TStringList.Create;
  try
    Parts.Delimiter := ',';
    Parts.StrictDelimiter := True;
    Parts.DelimitedText := AValue;
    for I := 0 to Parts.Count - 1 do
    begin
      Name := LowerCase(Trim(Parts[I]));
      if Name = '' then
        Continue;
      if Name = 'none' then
        HasNone := True
      else if Name = 'all' then
        HasAll := True
      else if not FindFeature(Name, F) then
      begin
        AError := Format(rsAgentConfig_ErrUnknownTool, [Name]);
        Exit;
      end
      else
        Include(AFeatures, F);
    end;
    if HasNone and HasAll then
    begin
      AError := rsAgentConfig_ErrCannotMixNoneAll;
      Exit;
    end;
    if HasNone and (AFeatures <> []) then
    begin
      AError := rsAgentConfig_ErrNoneWithOthers;
      Exit;
    end;
    if HasAll then
      for F := Low(TAgentFeature) to High(TAgentFeature) do
        Include(AFeatures, F);
    if HasNone then
      AFeatures := [];
    Result := True;
  finally
    Parts.Free;
  end;
end;

function FormatShortHelp: string;
var
  Formatter: TConsoleTextFormatter;

  procedure Header(const AText: string);
  begin
    Formatter.AddHeader(AText);
  end;

  procedure Row(const AName, ADesc: string);
  begin
    Formatter.AddRow(AName, ADesc);
  end;

begin
  Formatter := TConsoleTextFormatter.Create;
  try
    Formatter.AddFullLine('# ' + rsAgentConfig_HelpTitle);

    Header(rsAgentConfig_HelpCommands);
    Row('cd [path]', rsAgentConfig_HelpCmdCd);
    Row('pwd', rsAgentConfig_HelpCmdPwd);
    Row('new', rsAgentConfig_HelpCmdNew);
    Row('cls / clear', rsAgentConfig_HelpCmdCls);
    Row('set <name> <value>', rsAgentConfig_HelpCmdSet);
    Row('get <name>', rsAgentConfig_HelpCmdGet);
    Row('config', rsAgentConfig_HelpCmdConfig);
    Row('models', rsAgentConfig_HelpCmdModels);
    Row('history', rsAgentConfig_HelpCmdHistory);
    Row('systemprompt', rsAgentConfig_HelpCmdSystemPrompt);
    Row('exit / quit', rsAgentConfig_HelpCmdExit);

    Header(rsAgentConfig_HelpAgent);
    Row('help agent', rsAgentConfig_HelpAgentProps);
    Row('help modes', rsAgentConfig_HelpModes);
    Row('help planning', rsAgentConfig_HelpPlanning);
    Row('help tools', rsAgentConfig_HelpTools);
    Row('help skills', rsAgentConfig_HelpSkills);
    Row('help prompts', rsAgentConfig_HelpPrompts);

    Header(rsAgentConfig_HelpChatsProjects);
    Row('help chats', rsAgentConfig_HelpChats);
    Row('help projects', rsAgentConfig_HelpProjects);

    Header(rsAgentConfig_HelpTerminal);
    Row('help terminal', rsAgentConfig_HelpTerminalSettings);
    Row('help colors', rsAgentConfig_HelpColors);
    Row('help shortcuts', rsAgentConfig_HelpShortcuts);
    Row('ollama help', rsAgentConfig_HelpOllamaServer);

    Formatter.AddHeader(rsAgentConfig_HelpSectionHint);
    Formatter.AddFullLine('# ' + rsAgentConfig_HelpDetailedHint);
    Formatter.Finish;
    Result := Formatter.Lines.Text;
  finally
    Formatter.Free;
  end;
end;

function FormatHelpSection(const ASection: string): string;
var
  Formatter: TConsoleTextFormatter;
  S: string;

  procedure Header(const AText: string);
  begin
    Formatter.AddHeader(AText);
  end;

  procedure Row(const AName, ADesc: string);
  begin
    Formatter.AddRow(AName, ADesc);
  end;

begin
  Formatter := TConsoleTextFormatter.Create;
  try
    S := LowerCase(Trim(ASection));

    if S = 'project' then S := 'projects'
    else if S = 'chat' then S := 'chats'
    else if S = 'mode' then S := 'modes'
    else if S = 'tool' then S := 'tools'
    else if S = 'skill' then S := 'skills'
    else if S = 'prompt' then S := 'prompts'
    else if S = 'color' then S := 'colors'
    else if S = 'shortcut' then S := 'shortcuts'
    else if S = 'prefix' then S := 'prefixes'
    else if S = 'plan' then S := 'planning';

    if S = 'agent' then
    begin
      Header(rsAgentConfig_HdrOllama);
      Row('active', rsAgentConfig_HelpActive);
      Row('baseurl', rsAgentConfig_HelpBaseUrl);
      Row('keepalive', rsAgentConfig_HelpKeepAlive);
      Row('context', rsAgentConfig_HelpContext);
      Row('connectiontimeout', rsAgentConfig_HelpConnectionTimeout);
      Row('requesttimeout', rsAgentConfig_HelpRequestTimeout);
      Row('pulltimeout', rsAgentConfig_HelpPullTimeout);
      Row('modeltimeout', rsAgentConfig_HelpModelTimeout);

      Header(rsAgentConfig_HdrAgent);
      Row('model', rsAgentConfig_HelpModel);
      Row('systemprompt', rsAgentConfig_HelpSystemPrompt);
      Row('maxsteps', rsAgentConfig_HelpMaxSteps);
      Row('maxplanrequests', rsAgentConfig_HelpMaxPlanRequests);
      Row('streaming', rsAgentConfig_HelpStreaming);
      Row('think', rsAgentConfig_HelpThink);
      Row('tools', rsAgentConfig_HelpTools2);
      Row('rootpath', rsAgentConfig_HelpRootPath);
      Row('keephistory', rsAgentConfig_HelpKeepHistory);
      Row('log', rsAgentConfig_HelpLog);
      Row('logtoolresult', rsAgentConfig_HelpLogToolResult);
      Row('loadagentsmd', rsAgentConfig_HelpLoadAgentsMd);
      Row('agentsfilename', rsAgentConfig_HelpAgentsFileName);
      Row('allowaccesstosystem', rsAgentConfig_HelpAllowAccessToSystem);
      Row('blocksensitivefiles', rsAgentConfig_HelpBlockSensitiveFiles);
      Row('execcommandtimeout', rsAgentConfig_HelpExecCommandTimeout);
      Row('maxtooloutputbytes', rsAgentConfig_HelpMaxToolOutputBytes);
      Row('previewlimit', rsAgentConfig_HelpPreviewLimit);

      Header(rsAgentConfig_HdrWeb);
      Row('web.searchurl', rsAgentConfig_HelpWebSearchUrl);
      Row('web.useragent', rsAgentConfig_HelpWebUserAgent);
      Row('web.timeout', rsAgentConfig_HelpWebTimeout);
      Row('web.maxbytes', rsAgentConfig_HelpWebMaxBytes);
      Row('web.striphtml', rsAgentConfig_HelpWebStripHtml);
      Row('web.blocklocalhost', rsAgentConfig_HelpWebBlockLocalhost);
      Row('web.blockprivateips', rsAgentConfig_HelpWebBlockPrivateIPs);
      Row('web.allowedhosts', rsAgentConfig_HelpWebAllowedHosts);

      Header(rsAgentConfig_HdrValues);
      Row('boolean', rsAgentConfig_HelpBooleanValues);
      Row('list', rsAgentConfig_HelpListValues);
      Row('text', rsAgentConfig_HelpTextValues);
      Row('runtime', rsAgentConfig_HelpRuntimeValues);

      Header(rsAgentConfig_HdrExamples);
      Formatter.AddFullLine('  *set baseurl http://192.168.1.10:11434*');
      Formatter.AddFullLine('  *set model qwen2.5:7b*');
      Formatter.AddFullLine('  *set maxtooloutputbytes 200000*');
    end
    else if S = 'modes' then
    begin
      Header(rsAgentConfig_HdrModes);
      Row('talk', rsAgentConfig_ModeTalkDesc);
      Row('task', rsAgentConfig_ModeTaskDesc);
      Row('plan', rsAgentConfig_ModePlanDesc);
      Row('interview', rsAgentConfig_ModeInterviewDesc);

      Header(rsAgentConfig_HdrCommands);
      Row('get mode', rsAgentConfig_ModeGetMode);
      Row('set mode <mode>', rsAgentConfig_ModeSetMode);
      Row('Ctrl+Space', rsAgentConfig_ModeCycle);

      Header(rsAgentConfig_HdrModeBehavior);
      Row('talk', rsAgentConfig_ModeTalkBehavior);
      Row('task', rsAgentConfig_ModeTaskBehavior);
      Row('plan', rsAgentConfig_ModePlanBehavior);
      Row('interview', rsAgentConfig_ModeInterviewBehavior);
    end
    else if S = 'planning' then
    begin
      Header(rsAgentConfig_HdrPlanning);
      Row('get plan', rsAgentConfig_PlanGet);
      Row('set plan', rsAgentConfig_PlanClear);
      Row('set plan <text>', rsAgentConfig_PlanCreate);

      Header(rsAgentConfig_HdrPlanFormat);
      Row('one step per line', rsAgentConfig_PlanFormatLine);
      Row('indented steps', rsAgentConfig_PlanFormatIndent);
      Row('set plan <text>', rsAgentConfig_PlanFormatSet);

      Header(rsAgentConfig_HdrRelatedSettings);
      Row('maxplanrequests', rsAgentConfig_PlanMaxRequests);
      Row('tools', rsAgentConfig_PlanTools);
    end
    else if S = 'tools' then
    begin
      Header(rsAgentConfig_HdrAgentTools);
      Row('filetools', rsAgentConfig_ToolFileToolsDesc);
      Row('exec', rsAgentConfig_ToolExecDesc);
      Row('git', rsAgentConfig_ToolGitDesc);
      Row('interactive', rsAgentConfig_ToolInteractiveDesc);
      Row('finish', rsAgentConfig_ToolFinishDesc);
      Row('web', rsAgentConfig_ToolWebDesc);
      Row('skills', rsAgentConfig_ToolSkillsDesc);
      Row('plan', rsAgentConfig_ToolPlanDesc);

      Header(rsAgentConfig_HdrToolConfig);
      Row('get tools', rsAgentConfig_ToolGet);
      Row('set tools <list>', rsAgentConfig_ToolSet);
      Row('set tools all', rsAgentConfig_ToolSetAll);
      Row('set tools none', rsAgentConfig_ToolSetNone);

      Header(rsAgentConfig_HdrExamples);
      Formatter.AddFullLine('  *set tools filetools, exec*');
      Formatter.AddFullLine('  *set tools filetools, git, web*');
      Formatter.AddFullLine('  *get tools*');
    end
    else if S = 'skills' then
    begin
      Header(rsAgentConfig_HdrAgentSkills);

      Row('SkillsPath', rsAgentConfig_SkillSkillsPath);
      Row('SKILL.md', rsAgentConfig_SkillSkillMd);
      Row('references/', rsAgentConfig_SkillReferences);
      Row('scripts/', rsAgentConfig_SkillScripts);

      Header(rsAgentConfig_HdrCommands);
      Row('skills', rsAgentConfig_SkillCmdList);
      Row('new skill <name> [text or file]', rsAgentConfig_SkillCmdNew);
      Row('get skill [name]', rsAgentConfig_SkillCmdGet);
      Row('set skill <name> from <file>', rsAgentConfig_SkillCmdSet);
      Row('remove skill <name>', rsAgentConfig_SkillCmdRemove);
      Row('skill search <query>', rsAgentConfig_SkillCmdSearch);
      Row('skill fetch <id>', rsAgentConfig_SkillCmdFetch);

      Header(rsAgentConfig_HdrAgentTools);
      Row('skill_search', rsAgentConfig_SkillToolSearch);
      Row('skill_fetch', rsAgentConfig_SkillToolFetch);
      Row('load_skill', rsAgentConfig_SkillToolLoad);

      Header(rsAgentConfig_HdrBehavior);
      Row('Behavior', rsAgentConfig_SkillBehLoaded);
      Row('System prompt', rsAgentConfig_SkillBehPrompt);
      Row('Loading', rsAgentConfig_SkillBehLoad);
      Row('Security', rsAgentConfig_SkillBehSecurity);
      Row('Scripts', rsAgentConfig_SkillBehScripts);

      Header(rsAgentConfig_HdrSkillsOptions);
      Row('skills.searchurl', rsAgentConfig_SkillOptSearchUrl);
      Row('skills.downloadurl', rsAgentConfig_SkillOptDownloadUrl);
      Row('skills.useragent', rsAgentConfig_SkillOptUserAgent);
      Row('skills.timeout', rsAgentConfig_SkillOptTimeout);
      Row('skills.maxbytes', rsAgentConfig_SkillOptMaxBytes);
      Row('skills.searchlimit', rsAgentConfig_SkillOptSearchLimit);
      Row('skills.detailedsearch', rsAgentConfig_SkillOptDetailedSearch);
    end
    else if S = 'prompts' then
    begin
      Header(rsAgentConfig_HdrPrompts);
      Row('systemprompt', rsAgentConfig_PromptShowSystem);
      Row('set systemprompt <text>', rsAgentConfig_PromptSetSystem);
      Row('set systemprompt from <file>', rsAgentConfig_PromptSetSystemFrom);
      Row('set projectprompt <text>', rsAgentConfig_PromptSetProject);
      Row('get projectprompt', rsAgentConfig_PromptGetProject);
      Row('set chatprompt <text>', rsAgentConfig_PromptSetChat);
      Row('get chatprompt', rsAgentConfig_PromptGetChat);

      Header(rsAgentConfig_HdrPromptComposition);
      Row('System prompt', rsAgentConfig_PromptCompSystem);
      Row('Project prompt', rsAgentConfig_PromptCompProject);
      Row('Chat prompt', rsAgentConfig_PromptCompChat);

      Header(rsAgentConfig_HdrExamples);
      Formatter.AddFullLine('  *set systemprompt from prompt.txt*');
      Formatter.AddFullLine('  *systemprompt*');
      Formatter.AddFullLine('  *set chatprompt You are an expert Pascal developer*');
      Formatter.AddFullLine('  *set projectprompt Follow project coding conventions*');
    end
    else if S = 'chats' then
    begin
      Header(rsAgentConfig_HdrChats);
      Row('new', rsAgentConfig_ChatNew);
      Row('get chat', rsAgentConfig_ChatList);
      Row('set chat <name>', rsAgentConfig_ChatSwitch);
      Row('set chat archive [0|1]', rsAgentConfig_ChatArchive);
      Row('set chatname <name>', rsAgentConfig_ChatRename);
      Row('get chatname', rsAgentConfig_ChatName);
      Row('remove chat <name>', rsAgentConfig_ChatRemove);
      Row('cls / clear', rsAgentConfig_ChatClear);

      Header(rsAgentConfig_HdrChatInstructions);
      Row('set chatprompt <text>', rsAgentConfig_ChatSetPrompt);
      Row('get chatprompt', rsAgentConfig_ChatGetPrompt);

      Header(rsAgentConfig_HdrExamples);
      Formatter.AddFullLine('  *get chat*');
      Formatter.AddFullLine('  *set chat My project*');
      Formatter.AddFullLine('  *set chatname Main project*');
      Formatter.AddFullLine('  *get chatname*');
      Formatter.AddFullLine('  *set chat archive*');
      Formatter.AddFullLine('  *set chat archive 0*');

      Header(rsAgentConfig_HdrKeyboardShortcuts);
      Row('Ctrl+N', rsAgentConfig_ScNewChat);
      Row('Ctrl+Left/Right', rsAgentConfig_ScSwitchChat);
      Row('Ctrl+Shift+Del', rsAgentConfig_ScDeleteChat);
      Row('Alt+Delete', rsAgentConfig_ScClearChat);
      Row('Ctrl+Backspace', rsAgentConfig_ScRemoveLast);
      Row('Alt+PageUp/Down', rsAgentConfig_ScNavigateUser);
      Row('Alt+A', rsAgentConfig_ScToggleArchive);
    end
    else if S = 'projects' then
    begin
      Header(rsAgentConfig_HdrProjects);
      Row('new project <name>', rsAgentConfig_ProjNew);
      Row('set project <name>', rsAgentConfig_ProjSwitch);
      Row('get project', rsAgentConfig_ProjList);
      Row('set projectname <name>', rsAgentConfig_ProjRename);
      Row('remove project <name>', rsAgentConfig_ProjRemove);

      Header(rsAgentConfig_HdrProjectInstructions);
      Row('set projectprompt <text>', rsAgentConfig_ProjSetPrompt);
      Row('get projectprompt', rsAgentConfig_ProjGetPrompt);

      Header(rsAgentConfig_HdrExamples);
      Formatter.AddFullLine('  *new project PlainConsole*');
      Formatter.AddFullLine('  *set project TestProject*');
      Formatter.AddFullLine('  *set projectname PlainConsole*');
      Formatter.AddFullLine('  *set projectprompt Follow project coding conventions*');
      Formatter.AddFullLine('  *get projectprompt*');
    end
    else if (S = 'terminal') or (S = 'term') then
    begin
      Header(rsAgentConfig_HdrTerminalSettings);
      Row('term.path', rsAgentConfig_TermPath);
      Row('term.shell', rsAgentConfig_TermShell);
      Row('term.showthinking', rsAgentConfig_TermShowThinking);
      Row('term.keepscrollposition', rsAgentConfig_TermKeepScroll);
      {$IFDEF WINDOWS}
      Row('term.cursor', 'default|blinkingblock|steadyblock|blinkingunderline|steadyunderline|blinkingbar|steadybar|thickunderline');
      {$ELSE}
      Row('term.cursor', 'default|blinkingblock|steadyblock|blinkingunderline|steadyunderline|blinkingbar|steadybar');
      {$ENDIF}
      Row('term.showagentstats', rsAgentConfig_TermShowAgentStats);
      Row('term.showtooloutput', rsAgentConfig_TermShowToolOutput);
      Row('term.showtoolwrite', rsAgentConfig_TermShowToolWrite);
      Row('term.showtoolread', rsAgentConfig_TermShowToolRead);
      Row('term.previewreadlimit', rsAgentConfig_TermPreviewReadLimit);
      Row('term.agentstatsformat', rsAgentConfig_TermAgentStatsFormat);
      Row('term.toolcall', rsAgentConfig_TermToolCall);
      Row('term.thinkinglabel', rsAgentConfig_TermThinkingLabel);
      Row('term.prompt', rsAgentConfig_TermPrompt);
      Row('term.commandtimeout', rsAgentConfig_TermCommandTimeout);

      Header(rsAgentConfig_HdrTerminalTemplates);
      Formatter.AddFullLine('  `term.agentstatsformat`');
      Formatter.AddFullLine('    {duration}, {ops}, {tool_count}, {tool_duration},');
      Formatter.AddFullLine('    {thinking_count}, {thinking_duration}, {answer_count}, {answer_duration},');
      Formatter.AddFullLine('    {prompt_tokens}, {eval_tokens}, {total_tokens}, {cached_tokens},');
      Formatter.AddFullLine('    {context_used}, {context_total},');
      Formatter.AddFullLine('    {prompt_duration}, {eval_duration}, {model_duration}, {load_duration},');
      Formatter.AddFullLine('    {prompt_speed}, {eval_speed}');
      Formatter.AddFullLine('  `term.toolcall`');
      Formatter.AddFullLine('    {op}, {name}, {target}, {preview}, {args}, {result}');
      Formatter.AddFullLine(rsAgentConfig_TplToolCallJson);
      Formatter.AddFullLine('  `term.prompt`');
      Formatter.AddFullLine('    {info}, {model}, {default}, {path}, {shell},');
      Formatter.AddFullLine('    {context_used}, {context_total}, {context_percent}, {context},');
      Formatter.AddFullLine('    {context_used_kb}, {context_total_kb}, {context_kb},');
      Formatter.AddFullLine('    {mode}, {plan}, {project}, {chat}, {chatindex}');
      Formatter.AddFullLine('  `term.thinkinglabel`');
      Formatter.AddFullLine(rsAgentConfig_TplThinkingLabel);
      Formatter.AddFullLine('  `term.escdelay`');
      Formatter.AddFullLine(rsAgentConfig_TplEscDelay);

      Header(rsAgentConfig_HdrPrefixes);
      Row('!', rsAgentConfig_PrefixForceShell);
      Row('@', rsAgentConfig_PrefixForceCmd);
      Row('#', rsAgentConfig_PrefixForcePwsh);
      Row('%', rsAgentConfig_PrefixForceBash);
      Row('?', rsAgentConfig_PrefixForceAgent);

      Header(rsAgentConfig_HdrValues);
      Row('boolean', rsAgentConfig_HelpBooleanValues);
      Row('list', rsAgentConfig_HelpListValues);
      Row('text', rsAgentConfig_HelpTextValues);

      Header(rsAgentConfig_HdrExamples);
      Formatter.AddFullLine('  *set term.prompt "[{info}][{mode} {plan}]{project}\{chat}({chatindex})\{path} {shell}> "*');
      Formatter.AddFullLine(
        '  *set term.agentstatsformat "[DONE] {duration} {eval_speed}tok/s | {ops} ops | Tools: {tool_count}/{tool_duration} | Thinking: {thinking_count}/{thinking_duration} | Answers: {answer_count}/{answer_duration}"*');
      Formatter.AddFullLine('  *set term.toolcall "{op}{name} {target}' + LineEnding + '{preview}' + LineEnding +
        '{args}' + LineEnding + '{result}"*');
      Formatter.AddFullLine('  *set term.thinkinglabel "[Thinking]"*');
      Formatter.AddFullLine('  *set term.cursor default*');

      Header(rsAgentConfig_HdrKeyboardShortcuts);
      Row('Enter', rsAgentConfig_ScSubmit);
      Row('Shift+Enter', rsAgentConfig_ScNewLine);
      Row('Ctrl+Enter', rsAgentConfig_ScNewLine);
      Row('Ctrl+Up/Down', rsAgentConfig_ScHistoryNav);
      Row('Ctrl+Shift+Up/Down', rsAgentConfig_ScHistoryFirstLast);
      Row('Ctrl+Home/End', rsAgentConfig_ScCtrlHomeEnd);
      Row('Shift+PageUp/Down', rsAgentConfig_ScScrollPage);
      Row('PageUp/PageDown', rsAgentConfig_ScScrollBig);
      Row('Ctrl+Delete', rsAgentConfig_ScHistoryDelete);
      Row('Ctrl+A', rsAgentConfig_ScSelectOrCopy);
      Row('Ctrl+C', rsAgentConfig_ScCopyOrCancel);
      Row('Ctrl+X', rsAgentConfig_ScCut);
      Row('Ctrl+V', rsAgentConfig_ScPaste);
      Row('Shift+Left/Right', rsAgentConfig_ScSelectText);
      Row('Left/Right', rsAgentConfig_ScMoveCursor);
      Row('Up/Down', rsAgentConfig_ScMoveVertical);
      Row('Home/End', rsAgentConfig_ScHomeEnd);
      Row('Escape', rsAgentConfig_ScEscape);
    end
    else if (S = 'colors') or (S = 'color') or (S = 'term.color') or (S = 'term.colors') then
    begin
      Header(rsAgentConfig_SectionTerminalColors);
      Row('term.color', rsAgentConfig_ColorUsage);
      Row('get term.color', rsAgentConfig_ColorShowScheme);
      Row('defaulttext', rsAgentConfig_ColorDefaultText);
      Row('thinkingtext', rsAgentConfig_ColorThinkingText);
      Row('planbadge', rsAgentConfig_ColorPlanBadge);
      Row('plantext', rsAgentConfig_ColorPlanText);
      Row('plancompleted', rsAgentConfig_ColorPlanCompleted);
      Row('welcomebadge', rsAgentConfig_ColorWelcomeBadge);
      Row('thinkingbadge', rsAgentConfig_ColorThinkingBadge);
      Row('errorbadge', rsAgentConfig_ColorErrorBadge);
      Row('warnbadge', rsAgentConfig_ColorWarnBadge);
      Row('agentdonebadge', rsAgentConfig_ColorAgentDoneBadge);
      Row('promptinput', rsAgentConfig_ColorPromptInput);
      Row('log', rsAgentConfig_ColorLog);
      Row('tooloutput.badge', rsAgentConfig_ColorToolOutputBadge);
      Row('tooloutput.readop', rsAgentConfig_ColorToolOutputReadOp);
      Row('tooloutput.writeop', rsAgentConfig_ColorToolOutputWriteOp);
      Row('tooloutput.key', rsAgentConfig_ColorToolOutputKey);
      Row('tooloutput.value', rsAgentConfig_ColorToolOutputValue);
      Row('tooloutput.stringvalue', rsAgentConfig_ColorToolOutputStringValue);
      Row('tooloutput.content', rsAgentConfig_ColorToolOutputContent);
      Row('tooloutput.previewadded', rsAgentConfig_ColorToolOutputPreviewAdded);
      Row('tooloutput.previewremoved', rsAgentConfig_ColorToolOutputPreviewRemoved);
      Row('tooloutput.previewlinenumber', rsAgentConfig_ColorToolOutputPreviewLineNumber);
      Row('tooloutput.previewaddedmarker', rsAgentConfig_ColorToolOutputPreviewAddedMarker);
      Row('tooloutput.previewremovedmarker', rsAgentConfig_ColorToolOutputPreviewRemovedMarker);
      Row('tooloutput.previewtext', rsAgentConfig_ColorToolOutputPreviewText);
      Row('markdown.marker', rsAgentConfig_ColorMdMarker);
      Row('markdown.bold', rsAgentConfig_ColorMdBold);
      Row('markdown.italic', rsAgentConfig_ColorMdItalic);
      Row('markdown.strikethrough', rsAgentConfig_ColorMdStrikethrough);
      Row('markdown.inlinecode', rsAgentConfig_ColorMdInlineCode);
      Row('markdown.fencedcode', rsAgentConfig_ColorMdFencedCode);
      Row('markdown.highlight', rsAgentConfig_ColorMdHighlight);
      Row('markdown.heading', rsAgentConfig_ColorMdHeading);
      Row('markdown.quote', rsAgentConfig_ColorMdQuote);
      Row('markdown.listmarker', rsAgentConfig_ColorMdListMarker);
      Row('markdown.linktext', rsAgentConfig_ColorMdLinkText);
      Row('markdown.linkurl', rsAgentConfig_ColorMdLinkUrl);

      Header(rsAgentConfig_HdrColors);
      Row('', 'black red green yellow blue magenta cyan gray');
      Row('', 'darkgray lightred lightgreen lightyellow lightblue');
      Row('', 'lightmagenta lightcyan white');
      Row('', rsAgentConfig_ColorDefaultSingle);
      Row('', rsAgentConfig_ColorOthersPair);

      Header(rsAgentConfig_HdrExamples);
      Formatter.AddFullLine('  *get term.color thinkingtext*');
      Formatter.AddFullLine('  *set term.color defaulttext white*');
      Formatter.AddFullLine('  *set term.color thinkingtext gray*');
      Formatter.AddFullLine('  *set term.color tooloutput.badge background blue*');
      Formatter.AddFullLine('  *set term.color errorbadge foreground white*');
      Formatter.AddFullLine('  *set term.color agentdonebadge foreground black*');
      Formatter.AddFullLine('  *set term.color markdown.marker darkgray*');
      Formatter.AddFullLine('  *set term.color planbadge background darkgray*');
    end
    else if (S = 'shortcuts') or (S = 'shortcut') then
    begin
      Header(rsAgentConfig_HdrKeyboardShortcuts);
      Header(rsAgentConfig_HdrInput);
      Row('Enter', rsAgentConfig_ScSubmit);
      Row('Shift+Enter / Ctrl+Enter', rsAgentConfig_ScNewLine);
      Row('Ctrl+A', rsAgentConfig_ScSelectOrCopy);
      Row('Ctrl+C', rsAgentConfig_ScCopyOrCancel);
      Row('Ctrl+X', rsAgentConfig_ScCut);
      Row('Ctrl+V', rsAgentConfig_ScPaste);
      Row('Ctrl+Backspace / Alt+Backspace', rsAgentConfig_ScRemoveLastMsg);
      Row('Left/Right', rsAgentConfig_ScMoveCursor);
      Row('Shift+Left/Right', rsAgentConfig_ScSelectText);
      Row('Up/Down', rsAgentConfig_ScMoveVertical);
      Row('Home/End', rsAgentConfig_ScHomeEnd);
      Row('Ctrl+Home/End', rsAgentConfig_ScCtrlHomeEnd);
      Row('Escape', rsAgentConfig_ScEscape);
      Header(rsAgentConfig_HdrChatsAndModes);
      Row('Ctrl+N', rsAgentConfig_ScNewChat);
      Row('Ctrl+Left/Right', rsAgentConfig_ScSwitchChat);
      Row('Ctrl+Shift+Left/Right', rsAgentConfig_ScMoveChat);
      Row('Ctrl+Shift+Delete', rsAgentConfig_ScDeleteChatConfirm);
      Row('Alt+Left/Right, NumPad +/-', rsAgentConfig_ProjSwitch);
      Row('Ctrl+Space', rsAgentConfig_ScCycleModes);
      Row('Alt+Delete', rsAgentConfig_ScClearChat);
      Row('Alt+A', rsAgentConfig_ScToggleArchive);
      Header(rsAgentConfig_HdrHistory);
      Row('Ctrl+Up/Down', rsAgentConfig_ScHistoryNav);
      Row('Ctrl+Shift+Up/Down', rsAgentConfig_ScHistoryFirstLast);
      Row('Ctrl+Delete', rsAgentConfig_ScHistoryDelete);
      Header(rsAgentConfig_HdrOutputNav);
      Row('PageUp/PageDown', rsAgentConfig_ScScrollPage);
      Row('Shift+PageUp/PageDown', rsAgentConfig_ScScrollBig);
      Row('Alt+PageUp/PageDown', rsAgentConfig_ScNavigateUser);
      Header(rsAgentConfig_HdrEscapeBehavior);
      Row('Esc, Esc', rsAgentConfig_ScEscEscExit);
      Row('term.escdelay', rsAgentConfig_ScEscDelay);
      Row('ask_user', rsAgentConfig_ScAskUserIgnore);
    end
    else if S = 'prefixes' then
    begin
      Header(rsAgentConfig_HdrCommandPrefixes);
      Row('!', rsAgentConfig_PrefixForceShell);
      Row('?', rsAgentConfig_PrefixForceAgent);
      Row('@', rsAgentConfig_PrefixForceCmd);
      Row('#', rsAgentConfig_PrefixForcePwsh);
      Row('%', rsAgentConfig_PrefixForceBash);

      Header(rsAgentConfig_HdrShellSwitching);
      Row('@ + Enter', rsAgentConfig_PrefixForceCmd);
      Row('# + Enter', rsAgentConfig_PrefixForcePwsh);
      Row('% + Enter', rsAgentConfig_PrefixForceBash);
      Row('', rsAgentConfig_PrefixShellSwitchHelp);
      Row('', rsAgentConfig_PrefixShellConfirm);
      Row('', rsAgentConfig_PrefixShellSupported);

      Header(rsAgentConfig_HdrPromptSymbol);
      Row('{shell}', rsAgentConfig_PrefixShellSymbol);
      Row('@', rsAgentConfig_PrefixForceCmd);
      Row('#', rsAgentConfig_PrefixForcePwsh);
      Row('%', rsAgentConfig_PrefixForceBash);
      Row('!', rsAgentConfig_PrefixShellUnknown);

      Header(rsAgentConfig_HdrExamples);
      Formatter.AddFullLine('  *# Get-Process*');
      Formatter.AddFullLine('  *@ dir*');
      Formatter.AddFullLine('  *% ls -la*');
      Formatter.AddFullLine('  *! dir*');
      Formatter.AddFullLine('  *? Explain how this command works*');
      Formatter.AddFullLine('  *' + rsAgentConfig_PrefixNoteAuto + '*');

      Header(rsAgentConfig_HdrNotes);
      Formatter.AddFullLine('  *' + rsAgentConfig_PrefixNoteStrip + '*');
      Formatter.AddFullLine('  *' + rsAgentConfig_PrefixNoteCmdPwsh + '*');
      Formatter.AddFullLine('  *' + rsAgentConfig_PrefixNoteBash + '*');
    end
    else
    begin
      Formatter.AddFullLine(Format(rsAgentConfig_HelpUnknownSection, [ASection]));
      Formatter.AddHeader(rsAgentConfig_HelpAvailableSections);
      Formatter.AddFullLine(rsAgentConfig_HelpAvailableList1);
      Formatter.AddFullLine(rsAgentConfig_HelpAvailableList2);
      Formatter.AddFullLine(rsAgentConfig_HelpAvailableList3);
    end;

    Formatter.Finish;
    Result := Formatter.Lines.Text;
  finally
    Formatter.Free;
  end;
end;

function FormatDetailedHelp(const AName: string): string;
var
  Formatter: TConsoleTextFormatter;
  Name, Canonical, Aliases, ValueType, Description: string;
  I: integer;
  Found: boolean;

  procedure Header(const AText: string);
  begin
    Formatter.AddHeader(AText);
  end;

  procedure Row(const AName, ADesc: string);
  begin
    Formatter.AddRow(AName, ADesc);
  end;

  procedure Text(const AText: string);
  begin
    Formatter.AddFullLine(AText);
  end;

  procedure Example(const AText: string);
  begin
    Formatter.AddFullLine('  *' + AText + '*');
  end;

  procedure PropertyHelp(const AProperty, ADescription, AType, ABehavior: string);
  begin
    Header(rsAgentConfig_LblDescription);
    Text('  ' + ADescription);
    Header(rsAgentConfig_LblUsage);
    Text('  set ' + AProperty + ' <value>');
    Text('  get ' + AProperty);
    Header(rsAgentConfig_LblValue);
    Row(rsAgentConfig_LblType, AType);
    if ABehavior <> string.Empty then
      Text('  ' + ABehavior);
  end;

begin
  Result := string.Empty;
  Name := LowerCase(Trim(AName));

  if Name = string.Empty then
    Exit;

  Formatter := TConsoleTextFormatter.Create;
  try
    Found := True;

    // Normalize command aliases and property prefixes
    if Name = 'terminal' then
      Name := 'term'
    else if Name = 'clear' then
      Name := 'cls'
    else if Name = 'quit' then
      Name := 'exit'
    else if Name = 'h' then
      Name := 'help'
    else if Name = '?' then
      Name := 'help'
    else if Name = 'ollama.ls' then
      Name := 'ollama.list'
    else if Name = 'ollama.delete' then
      Name := 'ollama.rm'
    else if (Name = 'ollama.--version') or (Name = 'ollama.-v') or (Name = 'ollama --version') or (Name = 'ollama -v') then
      Name := 'ollama.version'
    else if Name = 'context' then
      Name := 'ollama.context';

    // Terminal property documentation
    if Copy(Name, 1, 5) = 'term.' then
    begin
      Canonical := Copy(Name, 6, MaxInt);

      if Canonical = 'path' then
      begin
        Header('TERM.PATH');
        PropertyHelp('term.path',
          rsAgentConfig_BehTermPath,
          rsAgentConfig_TypeDirPath,
          rsAgentConfig_BehTermPathMustExist);
        Header(rsAgentConfig_HdrExamples);
        Example('set term.path C:\Projects');
        Example('get term.path');
      end
      else if Canonical = 'shell' then
      begin
        Header('TERM.SHELL');
        PropertyHelp('term.shell',
          rsAgentConfig_BehTermShell,
          rsAgentConfig_TypeExecPath,
          rsAgentConfig_BehTermShellNoEmpty);
        Header(rsAgentConfig_HdrExamples);
        Example('set term.shell pwsh.exe');
        Example('set term.shell powershell.exe');
        Example('get term.shell');
      end
      else if Canonical = 'showthinking' then
      begin
        Header('TERM.SHOWTHINKING');
        PropertyHelp('term.showthinking',
          rsAgentConfig_BehTermShowThinking,
          rsAgentConfig_TypeBoolean,
          rsAgentConfig_BehTermShowThinkingBool);
        Header(rsAgentConfig_HdrExamples);
        Example('set term.showthinking on');
        Example('set term.showthinking off');
      end
      else if Canonical = 'keepscrollposition' then
      begin
        Header('TERM.KEEPSCROLLPOSITION');
        PropertyHelp('term.keepscrollposition',
          rsAgentConfig_BehTermKeepScroll,
          rsAgentConfig_TypeBoolean,
          rsAgentConfig_BehTermKeepScrollDetail);
      end
      else if Canonical = 'showagentstats' then
      begin
        Header('TERM.SHOWAGENTSTATS');
        PropertyHelp('term.showagentstats',
          rsAgentConfig_BehTermShowAgentStats,
          rsAgentConfig_TypeBoolean,
          rsAgentConfig_BehTermShowAgentStatsDetail);
      end
      else if Canonical = 'showtooloutput' then
      begin
        Header('TERM.SHOWTOOLOUTPUT');
        PropertyHelp('term.showtooloutput',
          rsAgentConfig_BehTermShowToolOutput,
          rsAgentConfig_TypeBoolean,
          rsAgentConfig_BehTermShowToolOutputDetail);
      end
      else if Canonical = 'showtoolread' then
      begin
        Header('TERM.SHOWTOOLREAD');
        PropertyHelp('term.showtoolread',
          rsAgentConfig_BehTermShowToolRead,
          rsAgentConfig_TypeBoolean,
          rsAgentConfig_BehTermShowToolReadDetail);
      end
      else if Canonical = 'showtoolwrite' then
      begin
        Header('TERM.SHOWTOOLWRITE');
        PropertyHelp('term.showtoolwrite',
          rsAgentConfig_BehTermShowToolWrite,
          rsAgentConfig_TypeBoolean,
          rsAgentConfig_BehTermShowToolWriteDetail);
      end
      else if Canonical = 'previewreadlimit' then
      begin
        Header('TERM.PREVIEWREADLIMIT');
        PropertyHelp('term.previewreadlimit',
          rsAgentConfig_BehTermPreviewReadLimit,
          rsAgentConfig_TypeNonNegInt,
          rsAgentConfig_BehTermPreviewReadLimitDetail);
        Header(rsAgentConfig_HdrExamples);
        Example('set term.previewreadlimit 320');
        Example('set term.previewreadlimit 0');
      end
      else if Canonical = 'agentstatsformat' then
      begin
        Header('TERM.AGENTSTATSFORMAT');
        Text(rsAgentConfig_BehTermAgentStatsFormat);
        Text(rsAgentConfig_BehTermAgentStatsFormatDetail);
        Header(rsAgentConfig_LblUsage);
        Text('  set term.agentstatsformat <format>');
        Text('  get term.agentstatsformat');
        Header(rsAgentConfig_LblGeneralStats);
        Row('{duration}', rsAgentConfig_PhDuration);
        Row('{ops}', rsAgentConfig_PhOps);
        Row('{tool_count}', rsAgentConfig_PhToolCount);
        Row('{tool_duration}', rsAgentConfig_PhToolDuration);
        Row('{thinking_count}', rsAgentConfig_PhThinkingCount);
        Row('{thinking_duration}', rsAgentConfig_PhThinkingDuration);
        Row('{answer_count}', rsAgentConfig_PhAnswerCount);
        Row('{answer_duration}', rsAgentConfig_PhAnswerDuration);
        Header(rsAgentConfig_LblTokenStats);
        Row('{prompt_tokens}', rsAgentConfig_PhPromptTokens);
        Row('{eval_tokens}', rsAgentConfig_PhEvalTokens);
        Row('{total_tokens}', rsAgentConfig_PhTotalTokens);
        Row('{cached_tokens}', rsAgentConfig_PhCachedTokens);
        Row('{context_used}', rsAgentConfig_PhContextUsed);
        Row('{context_total}', rsAgentConfig_PhContextTotal);
        Header(rsAgentConfig_LblTimingStats);
        Row('{prompt_duration}', rsAgentConfig_PhPromptDuration);
        Row('{eval_duration}', rsAgentConfig_PhEvalDuration);
        Row('{model_duration}', rsAgentConfig_PhModelDuration);
        Row('{load_duration}', rsAgentConfig_PhLoadDuration);
        Header(rsAgentConfig_LblPerformance);
        Row('{prompt_speed}', rsAgentConfig_PhPromptSpeed);
        Row('{eval_speed}', rsAgentConfig_PhEvalSpeed);
        Header(rsAgentConfig_LblFormattingDetails);
        Text(rsAgentConfig_BehStatsDuration);
        Text(rsAgentConfig_BehStatsSpeed);
        Text(rsAgentConfig_BehStatsTokens);
        Text(rsAgentConfig_BehStatsUnavailable);
        Text(rsAgentConfig_BehStatsUnknown);
        Header(rsAgentConfig_HdrExamples);
        Example('set term.agentstatsformat "[DONE] {duration} | {eval_speed} tok/s"');
        Example('set term.agentstatsformat "{total_tokens} / {context_used} / {context_total}"');
        Example('set term.agentstatsformat "{prompt_tokens} prompt | {eval_tokens} generated | {cached_tokens} cached"');
        Example('set term.agentstatsformat "Tools: {tool_count} ({tool_duration}) | Thinking: {thinking_duration}"');
        Example('set term.agentstatsformat "Prompt: {prompt_speed} tok/s | Generation: {eval_speed} tok/s"');
      end
      else if Canonical = 'toolcall' then
      begin
        Header('TERM.TOOLCALL');
        Text(rsAgentConfig_BehTermToolCall);
        Text(rsAgentConfig_BehTermToolCallDetail);
        Header(rsAgentConfig_LblUsage);
        Text('  set term.toolcall <format>');
        Text('  get term.toolcall');
        Header(rsAgentConfig_LblStandardPlaceholders);
        Row('{op}', rsAgentConfig_PhOp);
        Row('{name}', rsAgentConfig_PhName);
        Row('{target}', rsAgentConfig_PhTarget);
        Row('{preview}', rsAgentConfig_PhPreview);
        Row('{args}', rsAgentConfig_PhArgs);
        Row('{result}', rsAgentConfig_PhResult);
        Header(rsAgentConfig_LblJsonArgPlaceholders);
        Text(rsAgentConfig_BehToolCallJsonRef);
        Text(rsAgentConfig_BehToolCallJsonAvail);
        Text(rsAgentConfig_BehToolCallJsonSchema);
        Header(rsAgentConfig_LblSpecialBehavior);
        Text(rsAgentConfig_BehToolCallArgsBlock);
        Text(rsAgentConfig_BehToolCallArgsHidden);
        Text(rsAgentConfig_BehToolCallResultPoint);
        Text(rsAgentConfig_BehToolCallResultAfter);
        Text(rsAgentConfig_BehToolCallFinishOwn);
        Header(rsAgentConfig_HdrExamples);
        Example('set term.toolcall "{op}{name} {target}' + LineEnding + '{preview}"');
        Example('set term.toolcall "{op}{name} {target}' + LineEnding + '{args}' + LineEnding + '{result}"');
      end
      else if Canonical = 'thinkinglabel' then
      begin
        Header('TERM.THINKINGLABEL');
        PropertyHelp('term.thinkinglabel',
          rsAgentConfig_BehTermThinkingLabel,
          rsAgentConfig_TypeNonEmptyText,
          rsAgentConfig_BehTermThinkingLabelDetail);
        Header(rsAgentConfig_HdrExamples);
        Example('set term.thinkinglabel "[Thinking]"');
      end
      else if Canonical = 'prompt' then
      begin
        Header('TERM.PROMPT');
        Text(rsAgentConfig_BehTermPrompt);
        Text(rsAgentConfig_BehTermPromptDetail);
        Header(rsAgentConfig_LblUsage);
        Text('  set term.prompt <format>');
        Text('  get term.prompt');
        Header(rsAgentConfig_LblPlaceholders);
        Row('{info}', rsAgentConfig_PhInfo);
        Row('{model}', rsAgentConfig_PhModel);
        Row('{default}', rsAgentConfig_PhDefault);
        Row('{path}', rsAgentConfig_PhPath);
        Row('{shell}', rsAgentConfig_PhShell);
        Row('{mode}', rsAgentConfig_PhMode);
        Row('{plan}', rsAgentConfig_PhPlan);
        Row('{project}', rsAgentConfig_PhProject);
        Row('{chat}', rsAgentConfig_PhChat);
        Row('{chatindex}', rsAgentConfig_PhChatIndex);
        Row('{context_used}', rsAgentConfig_PhContextUsed);
        Row('{context_total}', rsAgentConfig_PhContextTotal);
        Row('{context_percent}', rsAgentConfig_PhContextPercent);
        Row('{context}', rsAgentConfig_PhContext);
        Row('{context_used_kb}', rsAgentConfig_PhContextUsedKb);
        Row('{context_total_kb}', rsAgentConfig_PhContextTotalKb);
        Row('{context_kb}', rsAgentConfig_PhContextKb);
        Header(rsAgentConfig_HdrExamples);
        Example('set term.prompt "[{info}] {project}\{chat} {path} {shell}> "');
        Example('set term.prompt "[{mode}] [{context_percent}%] {path}> "');
      end
      else if Canonical = 'commandtimeout' then
      begin
        Header('TERM.COMMANDTIMEOUT');
        PropertyHelp('term.commandtimeout',
          rsAgentConfig_BehTermCommandTimeout,
          rsAgentConfig_TypeNonNegIntMs,
          rsAgentConfig_BehTermCommandTimeoutDetail);
      end
      else if Canonical = 'escdelay' then
      begin
        Header('TERM.ESCDELAY');
        PropertyHelp('term.escdelay',
          rsAgentConfig_BehTermEscDelay,
          rsAgentConfig_TypeNonNegIntMs,
          rsAgentConfig_BehTermEscDelayDetail);
        Header(rsAgentConfig_LblKeyboardBehavior);
        Text(rsAgentConfig_BehTermEscExit);
        Text(rsAgentConfig_BehTermEscAsk);
        Text(rsAgentConfig_BehTermEscClear);
        Text(rsAgentConfig_BehTermEscWindows);
      end
      else if Canonical = 'cursor' then
      begin
        Header('TERM.CURSOR');
        PropertyHelp('term.cursor',
          rsAgentConfig_BehTermCursor,
          rsAgentConfig_TypeCursorStyle,
          rsAgentConfig_BehTermCursorDetail);
      end
      else if Canonical = 'color' then
      begin
        Header('TERM.COLOR');
        Text(rsAgentConfig_BehTermColor);
        Header(rsAgentConfig_LblUsage);
        Text('  set term.color <role> <color>');
        Text('  set term.color <role> foreground <color>');
        Text('  set term.color <role> background <color>');
        Text('  get term.color');
        Text('  get term.color <role>');
        Header(rsAgentConfig_LblColorNames);
        Text('  black, red, green, yellow, blue, magenta, cyan, gray, darkgray,');
        Text('  lightred, lightgreen, lightyellow, lightblue, lightmagenta, lightcyan, white');
        Header(rsAgentConfig_LblColorRoles);
        Text(rsAgentConfig_BehTermColorRolesHint);
        Header(rsAgentConfig_HdrNotes);
        Text(rsAgentConfig_BehTermColorNotes1);
        Text(rsAgentConfig_BehTermColorNotes2);
        Text(rsAgentConfig_BehTermColorNotes3);
        Header(rsAgentConfig_HdrExamples);
        Example('set term.color defaulttext white');
        Example('set term.color errorbadge foreground white');
        Example('set term.color tooloutput.badge background blue');
        Example('set term.color markdown.marker darkgray');
      end
      else
        Found := False;
    end
    // Ollama subcommands
    else if Copy(Name, 1, 7) = 'ollama.' then
    begin
      Canonical := Copy(Name, 8, MaxInt);
      if Canonical = 'context' then
      begin
        Header('OLLAMA CONTEXT');
        Text(rsAgentConfig_BehOllamaContext);
        Header(rsAgentConfig_LblUsage);
        Text('  ollama context');
        Text('  ollama context <tokens>');
        Header(rsAgentConfig_LblArguments);
        Row('<tokens>', rsAgentConfig_BehOllamaContextArg);
        Header(rsAgentConfig_LblBehavior);
        Text(rsAgentConfig_BehOllamaContextNoArg);
        Text(rsAgentConfig_BehOllamaContextZero);
        Text(rsAgentConfig_BehOllamaContextPositive);
        Text(rsAgentConfig_BehOllamaContextInvalid);
        Header(rsAgentConfig_HdrExamples);
        Example('ollama context');
        Example('ollama context 8192');
        Example('ollama context 32768');
        Example('ollama context 0');
      end
      else if Canonical = 'list' then
      begin
        Header('OLLAMA LIST');
        Text(rsAgentConfig_BehOllamaList);
        Text(rsAgentConfig_BehOllamaListDetail);
        Header(rsAgentConfig_LblUsage);
        Text('  ollama list');
        Text('  ollama ls');
        Text('  models');
      end
      else if Canonical = 'ps' then
      begin
        Header('OLLAMA PS');
        Text(rsAgentConfig_BehOllamaPs);
        Header(rsAgentConfig_LblUsage);
        Text('  ollama ps');
      end
      else if Canonical = 'show' then
      begin
        Header('OLLAMA SHOW');
        Text(rsAgentConfig_BehOllamaShow);
        Header(rsAgentConfig_LblUsage);
        Text('  ollama show <model>');
      end
      else if Canonical = 'pull' then
      begin
        Header('OLLAMA PULL');
        Text(rsAgentConfig_BehOllamaPull);
        Header(rsAgentConfig_LblUsage);
        Text('  ollama pull <model>');
        Text(rsAgentConfig_BehOllamaPullProgress);
        Text(rsAgentConfig_BehOllamaPullCancel);
      end
      else if Canonical = 'rm' then
      begin
        Header('OLLAMA RM');
        Text(rsAgentConfig_BehOllamaRm);
        Header(rsAgentConfig_LblUsage);
        Text('  ollama rm <model>');
        Text(rsAgentConfig_BehOllamaRmAlias);
      end
      else if Canonical = 'copy' then
      begin
        Header('OLLAMA COPY');
        Text(rsAgentConfig_BehOllamaCopy);
        Header(rsAgentConfig_LblUsage);
        Text('  ollama copy <source> <destination>');
      end
      else if Canonical = 'create' then
      begin
        Header('OLLAMA CREATE');
        Text(rsAgentConfig_BehOllamaCreate);
        Header(rsAgentConfig_LblUsage);
        Text('  ollama create <name> <modelfile-path>');
      end
      else if Canonical = 'load' then
      begin
        Header('OLLAMA LOAD');
        Text(rsAgentConfig_BehOllamaLoad);
        Header(rsAgentConfig_LblUsage);
        Text('  ollama load <model>');
      end
      else if (Canonical = 'unload') or (Canonical = 'stop') then
      begin
        Header('OLLAMA UNLOAD');
        Text(rsAgentConfig_BehOllamaUnload);
        Header(rsAgentConfig_LblUsage);
        Text('  ollama unload <model>');
        Text('  ollama stop <model>');
      end
      else if Canonical = 'test' then
      begin
        Header('OLLAMA TEST');
        Text(rsAgentConfig_BehOllamaTest);
        Header(rsAgentConfig_LblUsage);
        Text('  ollama test <model>');
        Header(rsAgentConfig_LblBenchmark);
        Row('Prompt', rsAgentConfig_BehOllamaTestPrompt);
        Row('Generation', rsAgentConfig_BehOllamaTestGen);
        Row('Results', rsAgentConfig_BehOllamaTestResults);
      end
      else if Canonical = 'version' then
      begin
        Header('OLLAMA VERSION');
        Text(rsAgentConfig_BehOllamaVersion);
        Header(rsAgentConfig_LblUsage);
        Text('  ollama version');
        Text(rsAgentConfig_BehOllamaVersionAlias);
      end
      else
        Found := False;
    end
    // Built-in terminal commands
    else if Name = 'exit' then
    begin
      Header('EXIT / QUIT');
      Text(rsAgentConfig_BehExit);
      Header(rsAgentConfig_LblUsage);
      Text('  exit');
      Text('  quit');
      Header(rsAgentConfig_HdrKeyboardShortcuts);
      Text(rsAgentConfig_BehExitEsc);
      Text(rsAgentConfig_BehExitEscDelay);
      Text(rsAgentConfig_BehExitEscClear);
      Text(rsAgentConfig_BehExitEscAsk);
    end
    else if Name = 'cd' then
    begin
      Header('CD');
      Text(rsAgentConfig_BehCd);
      Header(rsAgentConfig_LblUsage);
      Text('  cd [path]');
      Text(rsAgentConfig_BehCdCmd);
      Text(rsAgentConfig_BehCdDrive);
      Header(rsAgentConfig_LblBehavior);
      Text(rsAgentConfig_BehCdNoArg);
      Text(rsAgentConfig_BehCdRelative);
      Text(rsAgentConfig_BehCdAbsolute);
      Text(rsAgentConfig_BehCdExist);
      Header(rsAgentConfig_HdrExamples);
      Example('cd ..');
      Example('cd C:\Projects');
      Example('cd');
    end
    else if Name = 'pwd' then
    begin
      Header('PWD');
      Text(rsAgentConfig_BehPwd);
      Header(rsAgentConfig_LblUsage);
      Text('  pwd');
    end
    else if Name = 'cls' then
    begin
      Header('CLS / CLEAR');
      Text(rsAgentConfig_BehCls);
      Header(rsAgentConfig_LblUsage);
      Text('  cls');
      Text('  clear');
      Header(rsAgentConfig_LblBehavior);
      Text(rsAgentConfig_BehClsHist);
      Text(rsAgentConfig_BehClsBuffers);
      Text(rsAgentConfig_BehClsNoNew);
      Text(rsAgentConfig_BehClsShortcut);
    end
    else if Name = 'new' then
    begin
      Header('NEW');
      Text(rsAgentConfig_BehNew);
      Header(rsAgentConfig_LblUsage);
      Text('  new');
      Text('  new project <name>');
      Text('  new skill <name>');
      Text('  new skill <name> from <text>');
      Header(rsAgentConfig_LblBehavior);
      Text(rsAgentConfig_BehNewInherit);
      Text(rsAgentConfig_BehNewProject);
      Text(rsAgentConfig_BehNewShortcut);
    end
    else if Name = 'remove' then
    begin
      Header('REMOVE');
      Text(rsAgentConfig_BehRemove);
      Header(rsAgentConfig_LblUsage);
      Text('  remove chat <name>');
      Text('  remove project <name>');
      Text('  remove skill <name>');
      Header(rsAgentConfig_LblBehavior);
      Text(rsAgentConfig_BehRemoveQuotes);
      Text(rsAgentConfig_BehRemoveRestore);
      Text(rsAgentConfig_BehRemoveProject);
      Text(rsAgentConfig_BehRemoveShortcut);
    end
    else if Name = 'history' then
    begin
      Header('HISTORY');
      Text(rsAgentConfig_BehHistory);
      Header(rsAgentConfig_LblUsage);
      Text('  history');
      Text(rsAgentConfig_BehHistoryNotChat);
      Text(rsAgentConfig_BehHistoryNav);
      Text(rsAgentConfig_BehHistoryJump);
    end
    else if Name = 'help' then
    begin
      Header('HELP');
      Text(rsAgentConfig_BehHelp);
      Header(rsAgentConfig_LblUsage);
      Text('  help');
      Text('  help <section>');
      Text('  help <command>');
      Text('  help shortcuts');
      Text('  help term.agentstatsformat');
      Text('  help ollama.context');
      Header(rsAgentConfig_LblBehavior);
      Text(rsAgentConfig_BehHelpSection);
      Text(rsAgentConfig_BehHelpDetailed);
      Text(rsAgentConfig_BehHelpCase);
      Text(rsAgentConfig_BehHelpAliases);
    end
    else if Name = 'set' then
    begin
      Header('SET');
      Text(rsAgentConfig_BehSet);
      Header(rsAgentConfig_LblUsage);
      Text('  set <name> <value>');
      Text('  set systemprompt from <file>');
      Text('  set skill <name> from <file>');
      Header(rsAgentConfig_LblBehavior);
      Text(rsAgentConfig_BehSetTerm);
      Text(rsAgentConfig_BehSetAgent);
      Text(rsAgentConfig_BehSetDedicated);
      Text(rsAgentConfig_BehSetParse);
      Text(rsAgentConfig_BehSetShortcut);
      Header(rsAgentConfig_LblValueFormats);
      Row(rsAgentConfig_TypeBoolean, rsAgentConfig_BehSetBool);
      Row(rsAgentConfig_TypeInteger, rsAgentConfig_BehSetInt);
      Row('List', rsAgentConfig_BehSetList);
      Row(rsAgentConfig_TypeText, rsAgentConfig_BehSetText);
      Header(rsAgentConfig_HdrExamples);
      Example('set streaming on');
      Example('set tools filetools, git, web');
      Example('set term.showthinking off');
      Example('set mode interview');
      Example('set systemprompt from prompt.txt');
    end
    else if Name = 'get' then
    begin
      Header('GET');
      Text(rsAgentConfig_BehGet);
      Header(rsAgentConfig_LblUsage);
      Text('  get <name>');
      Text('  get skill');
      Text('  get skill <name>');
      Header(rsAgentConfig_LblSupportedSpecialNames);
      Row('mode', rsAgentConfig_BehGetMode);
      Row('plan', rsAgentConfig_BehGetPlan);
      Row('chat', rsAgentConfig_BehGetChat);
      Row('chatname', rsAgentConfig_BehGetChatName);
      Row('chatprompt', rsAgentConfig_BehGetChatPrompt);
      Row('project', rsAgentConfig_BehGetProject);
      Row('projectprompt', rsAgentConfig_BehGetProjectPrompt);
      Row('term.*', rsAgentConfig_BehGetTerm);
      Row('other names', rsAgentConfig_BehGetOther);
      Header(rsAgentConfig_HdrExamples);
      Example('get model');
      Example('get term.prompt');
      Example('get mode');
      Example('get plan');
    end
    else if Name = 'config' then
    begin
      Header('CONFIG');
      Text(rsAgentConfig_BehConfig);
      Header(rsAgentConfig_LblUsage);
      Text('  config');
      Text('  config colors');
      Text('  settings');
      Header(rsAgentConfig_LblBehavior);
      Text(rsAgentConfig_BehConfigColors);
      Text(rsAgentConfig_BehConfigMarkdown);
    end
    else if Name = 'systemprompt' then
    begin
      Header('SYSTEMPROMPT');
      Text(rsAgentConfig_BehSystemPrompt);
      Header(rsAgentConfig_LblUsage);
      Text('  systemprompt');
      Header(rsAgentConfig_LblBehavior);
      Text(rsAgentConfig_BehSystemPromptTools);
      Text(rsAgentConfig_BehSystemPromptAvail);
      Text(rsAgentConfig_BehSystemPromptNoMod);
    end
    else if Name = 'skill' then
    begin
      Header('SKILL');

      Text(rsAgentConfig_BehSkill);
      Header(rsAgentConfig_LblUsage);
      Text('  skills');
      Text('  skill list');
      Text('  skill search <query>');
      Text('  skill fetch <owner/repository/skill>');
      Text('  skill show <name>');
      Text('  skill new <name>');
      Text('  skill new <name> from <text>');
      Text('  skill remove <name>');
      Text('  skill set <name> from <file>');

      Header(rsAgentConfig_LblBehavior);
      Text(rsAgentConfig_BehSkillStore);
      Text(rsAgentConfig_BehSkillSearch);
      Text(rsAgentConfig_BehSkillFetch);
      Text(rsAgentConfig_BehSkillSet);
      Text(rsAgentConfig_BehSkillRemove);
    end
    else if Name = 'models' then
    begin
      Header('MODELS');
      Text(rsAgentConfig_BehModels);
      Header(rsAgentConfig_LblUsage);
      Text('  models');
      Header(rsAgentConfig_LblBehavior);
      Text(rsAgentConfig_BehModelsFresh);
      Text(rsAgentConfig_BehModelsRequires);
    end
    else if Name = 'ollama' then
    begin
      Header('OLLAMA');
      Text(rsAgentConfig_BehOllama);
      Text(rsAgentConfig_BehOllamaNoCli);
      Header(rsAgentConfig_LblUsage);
      Text('  ollama <subcommand>');
      Header(rsAgentConfig_LblSubcommands);
      Row('list / ls', rsAgentConfig_BehOllamaListCmd);
      Row('ps', rsAgentConfig_BehOllamaPsCmd);
      Row('show', rsAgentConfig_BehOllamaShowCmd);
      Row('pull', rsAgentConfig_BehOllamaPullCmd);
      Row('rm / delete', rsAgentConfig_BehOllamaRmCmd);
      Row('copy', rsAgentConfig_BehOllamaCopyCmd);
      Row('create', rsAgentConfig_BehOllamaCreateCmd);
      Row('load / unload / stop', rsAgentConfig_BehOllamaLoadCmd);
      Row('test', rsAgentConfig_BehOllamaTestCmd);
      Row('context', rsAgentConfig_BehOllamaContextCmd);
      Row('version', rsAgentConfig_BehOllamaVersionCmd);
      Row('help', rsAgentConfig_BehOllamaHelpCmd);
      Text(rsAgentConfig_BehOllamaContextHint);
    end
    else if Name = 'version' then
    begin
      Header('VERSION');
      Text(rsAgentConfig_BehVersion);
      Header(rsAgentConfig_LblUsage);
      Text('  version');
      Text(rsAgentConfig_BehVersionNoEvent);
    end
    else
      Found := False;

    // Resolve registered agent properties and aliases
    if not Found then
    begin
      if Copy(Name, 1, 6) = 'agent.' then
        Name := Copy(Name, 7, MaxInt);

      if FindProperty(Name, Canonical) then
      begin
        Found := True;
        for I := Low(PROPERTIES) to High(PROPERTIES) do
          if PROPERTIES[I].Name = Canonical then
          begin
            Description := GetPropertyDescription(Canonical);
            Aliases := PROPERTIES[I].Aliases;
            case PROPERTIES[I].Kind of
              apkString: ValueType := rsAgentConfig_TypeString;
              apkInteger: ValueType := rsAgentConfig_TypeInteger;
              apkBoolean: ValueType := rsAgentConfig_TypeBoolean;
              apkFeatureSet: ValueType := rsAgentConfig_TypeFeatureSet;
              apkText: ValueType := rsAgentConfig_TypeText;
              apkHostList: ValueType := rsAgentConfig_TypeHostList;
              apkThinkMode: ValueType := rsAgentConfig_TypeThinkMode;
              else
                ;
            end;

            Header(UpperCase(Canonical));
            PropertyHelp(Canonical, Description, ValueType, string.Empty);

            if Aliases <> string.Empty then
              Row(rsAgentConfig_LblAliases, StringReplace(Aliases, ',', ', ', [rfReplaceAll]));

            if PROPERTIES[I].Runtime then
              Text(rsAgentConfig_BehRuntimeOnly)
            else
              Text(rsAgentConfig_BehPersistent);

            if Canonical = 'tools' then
            begin
              Header(rsAgentConfig_HdrAgentTools);
              Row('filetools', rsAgentConfig_ToolFileToolsDesc);
              Row('exec', rsAgentConfig_ToolExecDesc);
              Row('git', rsAgentConfig_ToolGitDesc);
              Row('interactive', rsAgentConfig_ToolInteractiveDesc);
              Row('finish', rsAgentConfig_ToolFinishDesc);
              Row('web', rsAgentConfig_ToolWebDesc);
              Row('plan', rsAgentConfig_ToolPlanDesc);
              Row('skills', rsAgentConfig_ToolSkillsDesc);
              Text(rsAgentConfig_BehToolsAllNone);
            end
            else if Canonical = 'think' then
            begin
              Header(rsAgentConfig_LblAcceptedValues);
              Row('default', rsAgentConfig_BehThinkDefault);
              Row('on', rsAgentConfig_BehThinkOn);
              Row('off', rsAgentConfig_BehThinkOff);
              Row('low / medium / high', rsAgentConfig_BehThinkLevel);
            end
            else if Canonical = 'systemprompt' then
            begin
              Header(rsAgentConfig_LblFileInput);
              Text(rsAgentConfig_BehSystemPromptFile);
              Text(rsAgentConfig_BehSystemPromptUtf8);
            end
            else if Canonical = 'defaultproject' then
            begin
              Header(rsAgentConfig_LblBehavior);
              Text(rsAgentConfig_BehDefaultProjectEmpty);
              Text(rsAgentConfig_BehDefaultProjectSelect);
              Text(rsAgentConfig_BehDefaultProjectMissing);
            end
            else if Canonical = 'defaultchat' then
            begin
              Header(rsAgentConfig_LblBehavior);
              Text(rsAgentConfig_BehDefaultChatEmpty);
              Text(rsAgentConfig_BehDefaultChatSelect);
              Text(rsAgentConfig_BehDefaultChatMissing);
              Text(rsAgentConfig_BehDefaultChatRestore);
            end
            else if Canonical = 'numctx' then
            begin
              Header(rsAgentConfig_LblBehavior);
              Text(rsAgentConfig_BehNumCtxZero);
              Text(rsAgentConfig_BehNumCtxRuntime);
              Text(rsAgentConfig_BehNumCtxCommand);
            end
            else if Canonical = 'keepalive' then
            begin
              Header(rsAgentConfig_LblValues);
              Row('-1', rsAgentConfig_BehKeepAliveIndef);
              Row('0', rsAgentConfig_BehKeepAliveUnload);
              Row('positive', rsAgentConfig_BehKeepAliveDuration);
            end
            else if Canonical = 'maxsteps' then
            begin
              Header(rsAgentConfig_LblBehavior);
              Text(rsAgentConfig_BehMaxStepsLimit);
              Text(rsAgentConfig_BehMaxStepsZero);
            end
            else if Canonical = 'maxplanrequests' then
            begin
              Header(rsAgentConfig_LblBehavior);
              Text(rsAgentConfig_BehMaxPlanLimit);
              Text(rsAgentConfig_BehMaxPlanZero);
            end
            else if Canonical = 'blocksensitivefiles' then
            begin
              Header(rsAgentConfig_LblSecurity);
              Text(rsAgentConfig_BehBlockSensitive);
              Text(rsAgentConfig_BehBlockSeparate);
            end
            else if Canonical = 'allowaccesstosystem' then
            begin
              Header(rsAgentConfig_LblSecurity);
              Text(rsAgentConfig_BehAllowAccess);
              Text(rsAgentConfig_BehAllowNoBlock);
            end
            else if Canonical = 'contextstrategy' then
            begin
              Header(rsAgentConfig_LblValues);
              Row('continue', rsAgentConfig_BehContextContinue);
              Row('summarize', rsAgentConfig_BehContextSummarize);
            end
            else if Canonical = 'contextreserve' then
            begin
              Header(rsAgentConfig_LblBehavior);
              Text(rsAgentConfig_BehContextReserveDefault);
              Text(rsAgentConfig_BehContextReserveZero);
              Text(rsAgentConfig_BehContextReserveLarge);
            end
            else if Canonical = 'web.searchurl' then
            begin
              Header(rsAgentConfig_LblTemplate);
              Row('{query}', rsAgentConfig_BehWebSearchQuery);
            end
            else if Canonical = 'web.allowedhosts' then
            begin
              Header(rsAgentConfig_LblBehavior);
              Text(rsAgentConfig_BehAllowedHostsList);
              Text(rsAgentConfig_BehAllowedHostsEmpty);
            end;

            Header(rsAgentConfig_HdrExamples);
            Example('get ' + Canonical);
            Example('set ' + Canonical + ' <value>');
            Break;
          end;
      end;
    end;

    if Found then
    begin
      Formatter.Finish;
      Result := Formatter.Lines.Text;
    end;
  finally
    Formatter.Free;
  end;
end;

function FormatOllamaHelp: string;
var
  Formatter: TConsoleTextFormatter;

  procedure Header(const AText: string);
  begin
    Formatter.AddHeader(AText);
  end;

  procedure Row(const ACmd, ADesc: string);
  begin
    Formatter.AddRow(ACmd, ADesc);
  end;

begin
  Formatter := TConsoleTextFormatter.Create;
  try
    Formatter.AddFullLine(rsAgentConfig_OllamaHelpIntro);

    Header(rsAgentConfig_OllamaHelpList);
    Row('ollama list', rsAgentConfig_OllamaHelpInstalled);
    Row('ollama ps', rsAgentConfig_OllamaHelpRunning);
    Row('ollama show <model>', rsAgentConfig_OllamaHelpDetails);
    Row('ollama version', rsAgentConfig_OllamaHelpVersion);

    Header(rsAgentConfig_OllamaHelpModels);
    Row('ollama pull <model>', rsAgentConfig_OllamaHelpPull);
    Row('ollama rm <model>', rsAgentConfig_OllamaHelpRm);
    Row('ollama copy <src> <dst>', rsAgentConfig_OllamaHelpCopy);
    Row('ollama create <name> <file>', rsAgentConfig_OllamaHelpCreate);

    Header(rsAgentConfig_OllamaHelpMemory);
    Row('ollama load <model>', rsAgentConfig_OllamaHelpLoad);
    Row('ollama unload <model>', rsAgentConfig_OllamaHelpUnload);
    Row('ollama stop <model>', rsAgentConfig_OllamaHelpStop);
    Row('ollama test <model>', rsAgentConfig_OllamaHelpTest);
    Header(rsAgentConfig_OllamaHelpOther);
    Row('ollama context', rsAgentConfig_OllamaHelpCtx);
    Row('ollama context <tokens>', rsAgentConfig_OllamaHelpCtxSet);
    Row('ollama help', rsAgentConfig_OllamaHelpHelp);

    Header(rsAgentConfig_OllamaHelpCtxExamples);
    Row('ollama context', rsAgentConfig_OllamaHelpCtx);
    Row('ollama context 8192', rsAgentConfig_OllamaHelpCtx8k);
    Row('ollama context 32768', rsAgentConfig_OllamaHelpCtx32k);
    Row('ollama context 262144', rsAgentConfig_OllamaHelpCtx256k);
    Row('ollama context 0', rsAgentConfig_OllamaHelpCtxDefault);
    Row('', rsAgentConfig_OllamaHelpCtxNote);

    Formatter.AddBlankLine;
    Formatter.AddFullLine(rsAgentConfig_OllamaHelpNoShell);
    Formatter.Finish;
    Result := Formatter.Lines.Text;
  finally
    Formatter.Free;
  end;
end;

function FormatAgentConfig(AAgent: TCustomOllamaAgent; ATermManager: TCustomTermManager; AColors: boolean): string;
var
  Formatter: TConsoleTextFormatter;

  procedure Row(const AName, AValue: string);
  begin
    Formatter.AddRow(AName, AValue, ': ');
  end;

  // Formats a foreground/background color pair
  function PairValue(const APair: TConsoleColorPair): string;
  begin
    Result := Format(rsAgentConfig_PairValue, [TermColorName(APair.Foreground), TermColorName(APair.Background)]);
  end;

begin
  Formatter := TConsoleTextFormatter.Create;
  try
    if AColors then
    begin
      if Assigned(ATermManager) then
      begin
        Formatter.AddHeader(rsAgentConfig_SectionTerminalColors);
        Row('defaulttext', TermColorName(ATermManager.Colors.DefaultText));
        Row('thinkingtext', TermColorName(ATermManager.Colors.ThinkingText));
        Row('plantext', TermColorName(ATermManager.Colors.PlanText));
        Row('plancompleted', TermColorName(ATermManager.Colors.PlanCompleted));
        Row('planbadge', PairValue(ATermManager.Colors.PlanBadge));
        Row('welcomebadge', PairValue(ATermManager.Colors.WelcomeBadge));
        Row('thinkingbadge', PairValue(ATermManager.Colors.ThinkingBadge));
        Row('errorbadge', PairValue(ATermManager.Colors.ErrorBadge));
        Row('warnbadge', PairValue(ATermManager.Colors.WarnBadge));
        Row('agentdonebadge', PairValue(ATermManager.Colors.AgentDoneBadge));
        Row('promptinput', PairValue(ATermManager.Colors.PromptInput));
        Row('log', PairValue(ATermManager.Colors.Log));
        Row('markdown.marker', TermColorName(ATermManager.Colors.Markdown.Marker));
        Row('markdown.bold', TermColorName(ATermManager.Colors.Markdown.Bold));
        Row('markdown.italic', TermColorName(ATermManager.Colors.Markdown.Italic));
        Row('markdown.strikethrough', TermColorName(ATermManager.Colors.Markdown.Strikethrough));
        Row('markdown.inlinecode', TermColorName(ATermManager.Colors.Markdown.InlineCode));
        Row('markdown.highlight', TermColorName(ATermManager.Colors.Markdown.Highlight));
        Row('markdown.heading', TermColorName(ATermManager.Colors.Markdown.Heading));
        Row('markdown.quote', TermColorName(ATermManager.Colors.Markdown.Quote));
        Row('markdown.listmarker', TermColorName(ATermManager.Colors.Markdown.ListMarker));
        Row('markdown.linktext', TermColorName(ATermManager.Colors.Markdown.LinkText));
        Row('markdown.linkurl', TermColorName(ATermManager.Colors.Markdown.LinkUrl));
        Row('markdown.fencedcode', TermColorName(ATermManager.Colors.Markdown.FencedCode));
        Row('tooloutput.badge', PairValue(ATermManager.Colors.ToolOutput.ToolBadge));
        Row('tooloutput.readop', PairValue(ATermManager.Colors.ToolOutput.ToolReadOp));
        Row('tooloutput.writeop', PairValue(ATermManager.Colors.ToolOutput.ToolWriteOp));
        Row('tooloutput.key', TermColorName(ATermManager.Colors.ToolOutput.Key));
        Row('tooloutput.value', TermColorName(ATermManager.Colors.ToolOutput.Value));
        Row('tooloutput.stringvalue', TermColorName(ATermManager.Colors.ToolOutput.StringValue));
        Row('tooloutput.content', TermColorName(ATermManager.Colors.ToolOutput.Content));
        Row('tooloutput.previewadded', PairValue(ATermManager.Colors.ToolOutput.PreviewAdded));
        Row('tooloutput.previewremoved', PairValue(ATermManager.Colors.ToolOutput.PreviewRemoved));
        Row('tooloutput.previewlinenumber', PairValue(ATermManager.Colors.ToolOutput.PreviewLineNumber));
        Row('tooloutput.previewaddedmarker', PairValue(ATermManager.Colors.ToolOutput.PreviewAddedMarker));
        Row('tooloutput.previewremovedmarker', PairValue(ATermManager.Colors.ToolOutput.PreviewRemovedMarker));
        Row('tooloutput.previewtext', TermColorName(ATermManager.Colors.ToolOutput.PreviewText));
      end;
    end
    else
    begin
      // Agent block
      Formatter.AddHeader(rsAgentConfig_SectionOllamaSettings);

      if not Assigned(AAgent) then
        Formatter.AddFullLine(rsAgentConfig_NoAgentAttached)
      else
      begin
        // OllamaManager settings
        if Assigned(AAgent.OllamaManager) then
        begin
          Row('active', BoolToStrValue(AAgent.OllamaManager.Active));
          if AAgent.OllamaManager.BaseURL = string.Empty then
            Row('baseurl', rsAgentConfig_Empty)
          else
            Row('baseurl', AAgent.OllamaManager.BaseURL);
          Row('keepalive', IntToStr(AAgent.OllamaManager.KeepAlive));
          Row('context', IntToStr(AAgent.OllamaManager.NumCtx));
          Row('connectiontimeout', IntToStr(AAgent.OllamaManager.ConnectionTimeout));
          Row('requesttimeout', IntToStr(AAgent.OllamaManager.RequestTimeout));
          Row('pulltimeout', IntToStr(AAgent.OllamaManager.PullTimeout));
          Row('modeltimeout', IntToStr(AAgent.OllamaManager.ModelTimeout));
          Formatter.AddBlankLine;
        end
        else
        begin
          Row('baseurl', rsAgentConfig_NoOllamaManager);
          Formatter.AddBlankLine;
        end;

        // Agent block
        Formatter.AddHeader(rsAgentConfig_SectionAgentSettings);

        Row('model', AAgent.ModelName);
        if string(AAgent.SystemPrompt) = string.Empty then
          Row('systemprompt', rsAgentConfig_Empty)
        else
          Row('systemprompt', AAgent.SystemPrompt.Preview(AAgent.PreviewLimit));

        if AAgent.DefaultProject = string.Empty then
          Row('defaultproject', rsAgentConfig_Empty)
        else
          Row('defaultproject', AAgent.DefaultProject);

        if AAgent.DefaultChat = string.Empty then
          Row('defaultchat', rsAgentConfig_Empty)
        else
          Row('defaultchat', AAgent.DefaultChat);

        Row('maxsteps', IntToStr(AAgent.MaxSteps));
        Row('maxplanrequests', IntToStr(AAgent.MaxPlanRequests));
        Row('streaming', BoolToStrValue(AAgent.Streaming));
        Row('think', ThinkModeToStr(AAgent.ThinkMode));
        Row('tools', FormatFeatures(AAgent.EnabledTools));
        Row('keephistory', BoolToStrValue(AAgent.KeepHistory));
        Row('log', BoolToStrValue(AAgent.Log));
        Row('logtoolresult', BoolToStrValue(AAgent.LogToolResult));
        Row('loadagentsmd', BoolToStrValue(AAgent.LoadAgentsMd));
        Row('agentsfilename', AAgent.AgentsFileName);
        Row('allowaccesstosystem', BoolToStrValue(AAgent.AllowAccessToSystem));
        Row('blocksensitivefiles', BoolToStrValue(AAgent.BlockSensitiveFiles));
        Row('execcommandtimeout', IntToStr(AAgent.ExecCommandTimeout));
        Row('maxtooloutputbytes', Format(rsAgentConfig_MaxToolOutputBytesValue, [IntToStr(AAgent.MaxToolOutputBytes)]));
        Row('previewlimit', IntToStr(AAgent.PreviewLimit));
        Row('contextstrategy', ContextStrategyToString(AAgent.ContextStrategy));
        Row('contextreserve', IntToStr(AAgent.ContextReserve));

        Formatter.AddBlankLine;
        Formatter.AddHeader(rsAgentConfig_SectionCurrentEnvironment);
        Row('project', AAgent.ProjectName);

        if Trim(AAgent.ProjectPrompt) = string.Empty then
          Row('projectprompt', rsAgentConfig_Empty)
        else
          Row('projectprompt', AAgent.ProjectPrompt.Preview(AAgent.PreviewLimit));

        if Assigned(AAgent.ActiveChat) then
        begin
          Row('chat', AAgent.ActiveChat.Name);

          if Trim(AAgent.ActiveChat.ChatPrompt) = string.Empty then
            Row('chatprompt', rsAgentConfig_Empty)
          else
            Row('chatprompt', AAgent.ActiveChat.ChatPrompt.Preview(AAgent.PreviewLimit));
        end
        else
        begin
          Row('chat', rsAgentConfig_None);
          Row('chatprompt', rsAgentConfig_Empty);
        end;

        Formatter.AddBlankLine;
        Formatter.AddHeader(rsAgentConfig_SectionWebOptions);
        Row('web.searchurl', AAgent.WebOptions.SearchUrl.Preview(AAgent.PreviewLimit));
        Row('web.useragent', AAgent.WebOptions.UserAgent.Preview(AAgent.PreviewLimit));
        Row('web.timeout', IntToStr(AAgent.WebOptions.RequestTimeout));
        Row('web.maxbytes', IntToStr(AAgent.WebOptions.MaxResponseBytes));
        Row('web.striphtml', BoolToStrValue(AAgent.WebOptions.StripHtml));
        Row('web.blocklocalhost', BoolToStrValue(AAgent.WebOptions.BlockLocalhost));
        Row('web.blockprivateips', BoolToStrValue(AAgent.WebOptions.BlockPrivateIPs));
        if AAgent.WebOptions.AllowedHosts.Count = 0 then
          Row('web.allowedhosts', rsAgentConfig_AnyHost)
        else if AAgent.WebOptions.AllowedHosts.Count > 5 then
          Row('web.allowedhosts', Format(rsAgentConfig_AllowedHostsMany, [IntToStr(AAgent.WebOptions.AllowedHosts.Count)]))
        else
          Row('web.allowedhosts', StringReplace(AAgent.WebOptions.AllowedHosts.CommaText, ',', ', ', [rfReplaceAll]));

        Formatter.AddBlankLine;
        Formatter.AddHeader(rsAgentConfig_SectionSkillsOptions);
        Row('skills.searchurl', AAgent.SkillsOptions.SearchUrl.Preview(AAgent.PreviewLimit));
        Row('skills.downloadurl', AAgent.SkillsOptions.DownloadUrl.Preview(AAgent.PreviewLimit));
        Row('skills.useragent', AAgent.SkillsOptions.UserAgent.Preview(AAgent.PreviewLimit));
        Row('skills.timeout', IntToStr(AAgent.SkillsOptions.RequestTimeout));
        Row('skills.maxbytes', IntToStr(AAgent.SkillsOptions.MaxResponseBytes));
        Row('skills.searchlimit', IntToStr(AAgent.SkillsOptions.SearchLimit));
        Row('skills.detailedsearch', BoolToStr(AAgent.SkillsOptions.DetailedSearch, 'on', 'off'));
      end;

      // Terminal settings
      if Assigned(ATermManager) then
      begin
        Formatter.AddBlankLine;
        Formatter.AddHeader(rsAgentConfig_SectionTerminal);
        Row('term.language', ATermManager.Language);
        Row('term.path', ATermManager.EffectivePath);
        Row('term.shell', ATermManager.ShellExec);
        Row('term.cursor', LowerCase(Copy(GetEnumName(TypeInfo(TTermCursorStyle), Ord(ATermManager.CursorStyle)), 4, MaxInt)));
        Row('term.showthinking', BoolToStr(ATermManager.ShowThinking, 'on', 'off'));
        Row('term.keepscrollposition', BoolToStr(ATermManager.KeepScrollPosition, 'on', 'off'));
        Row('term.showagentstats', BoolToStr(ATermManager.ShowAgentStats, 'on', 'off'));
        Row('term.showtooloutput', BoolToStr(ATermManager.ShowToolOutput, 'on', 'off'));
        Row('term.showtoolwrite', BoolToStr(ATermManager.ShowToolWrite, 'on', 'off'));
        Row('term.showtoolread', BoolToStr(ATermManager.ShowToolRead, 'on', 'off'));
        Row('term.previewreadlimit', IntToStr(ATermManager.PreviewReadLimit));
        Row('term.agentstatsformat', ATermManager.AgentStatsFormat);
        Row('term.toolcall', ATermManager.ToolCall);
        Row('term.thinkinglabel', ATermManager.ThinkingLabel);
        Row('term.prompt', ATermManager.Prompt);

        if ATermManager.CommandTimeout = 0 then
          Row('term.commandtimeout', rsAgentConfig_Unlimited)
        else
          Row('term.commandtimeout', IntToStr(ATermManager.CommandTimeout));

        Row('term.escdelay', IntToStr(ATermManager.EscDelay));
        Formatter.AddBlankLine;
        Formatter.AddFullLine(rsAgentConfig_ConfigColorsHint);
      end;
    end;

    Formatter.Finish;
    Result := Formatter.Lines.Text;
  finally
    Formatter.Free;
  end;
end;

function FormatModelsList(AAgent: TCustomOllamaAgent; out AError: string): string;
var
  Collector: TModelListCollector;
  OldConnectedHandler: TConnectedEvent;
  OldErrorHandler: TOllamaErrorEvent;
  StartTime: QWord;
  Timeout: integer;
  T: TStringList;
  I: integer;
begin
  Result := '';
  AError := '';
  if not Assigned(AAgent) then
  begin
    AError := rsAgentConfig_ErrNoAgent;
    Exit;
  end;
  if not Assigned(AAgent.OllamaManager) then
  begin
    AError := rsAgentConfig_ErrNoOllamaManager;
    Exit;
  end;
  if not AAgent.OllamaManager.Active then
  begin
    AError := rsAgentConfig_ErrManagerInactive;
    Exit;
  end;

  Collector := TModelListCollector.Create;
  try
    Collector.Models := TStringList.Create;
    Collector.Models.Sorted := True;
    Collector.Models.Duplicates := dupIgnore;
    Collector.Done := False;
    Collector.Success := False;
    Collector.ErrorMsg := '';

    // Fast path: manager already connected, use cached list without HTTP
    if AAgent.OllamaManager.IsConnected and not AAgent.OllamaManager.IsConnecting then
    begin
      Collector.Models.Assign(AAgent.OllamaManager.InstalledModels);
      Collector.Success := True;
      Collector.Done := True;
    end
    else
    begin
      OldConnectedHandler := AAgent.OllamaManager.OnConnected;
      OldErrorHandler := AAgent.OllamaManager.OnError;
      AAgent.OllamaManager.OnConnected := @Collector.OnConnected;
      AAgent.OllamaManager.OnError := @Collector.OnError;
      try
        AAgent.OllamaManager.RefreshModels;
        Timeout := AAgent.OllamaManager.RequestTimeout;
        if Timeout <= 0 then
          Timeout := 15000;
        StartTime := GetTickCount64;
        while (not Collector.Done) and (GetTickCount64 - StartTime < QWord(Timeout)) do
          CheckSynchronize(50);
        if Collector.Done and Collector.Success then
          Collector.Models.Assign(AAgent.OllamaManager.InstalledModels);
      finally
        AAgent.OllamaManager.OnConnected := OldConnectedHandler;
        AAgent.OllamaManager.OnError := OldErrorHandler;
      end;
    end;

    if not Collector.Done then
    begin
      AError := Format(rsAgentConfig_ErrModelsTimeout, [AAgent.OllamaManager.BaseURL]);
      Exit;
    end;
    if not Collector.Success then
    begin
      if Collector.ErrorMsg = '' then
        AError := rsAgentConfig_ErrModelsFetch
      else
        AError := Collector.ErrorMsg;
      Exit;
    end;

    T := TStringList.Create;
    try
      T.Add(Format(rsAgentConfig_ModelsHeader, [Collector.Models.Count, AAgent.OllamaManager.BaseURL]));
      if Collector.Models.Count = 0 then
        T.Add(rsAgentConfig_ModelsNoModels)
      else
        for I := 0 to Collector.Models.Count - 1 do
        begin
          if Collector.Models[I] = AAgent.ModelName then
            T.Add('  * ' + Collector.Models[I])
          else
            T.Add('    ' + Collector.Models[I]);
        end;
      T.Add('');
      T.Add(rsAgentConfig_ModelsFooter);
      Result := T.Text;
    finally
      T.Free;
    end;
  finally
    Collector.Models.Free;
    Collector.Free;
  end;
end;

function IsAgentProperty(const AName: string): boolean;
var
  Canonical: string;
begin
  Result := FindProperty(AName, Canonical);
end;

function GetAgentProperty(AAgent: TCustomOllamaAgent; const AName: string; out AValue, AError: string): boolean;
var
  Canonical: string;
begin
  Result := False;
  AValue := '';
  AError := '';
  if not Assigned(AAgent) then
  begin
    AError := rsAgentConfig_ErrNoAgent;
    Exit;
  end;
  if not FindProperty(AName, Canonical) then
  begin
    AError := Format(rsAgentConfig_ErrUnknownProperty, [AName]);
    Exit;
  end;
  // Manager-owned properties
  if (Canonical = 'baseurl') or (Canonical = 'keepalive') or (Canonical = 'connectiontimeout') or
    (Canonical = 'requesttimeout') or (Canonical = 'pulltimeout') or (Canonical = 'modeltimeout') or
    (Canonical = 'numctx') or (Canonical = 'active') then
  begin
    if not Assigned(AAgent.OllamaManager) then
    begin
      AError := rsAgentConfig_ErrNoOllamaManager;
      Exit;
    end;
    if Canonical = 'baseurl' then
      AValue := AAgent.OllamaManager.BaseURL
    else if Canonical = 'keepalive' then
      AValue := IntToStr(AAgent.OllamaManager.KeepAlive)
    else if Canonical = 'connectiontimeout' then
      AValue := IntToStr(AAgent.OllamaManager.ConnectionTimeout)
    else if Canonical = 'requesttimeout' then
      AValue := IntToStr(AAgent.OllamaManager.RequestTimeout)
    else if Canonical = 'pulltimeout' then
      AValue := IntToStr(AAgent.OllamaManager.PullTimeout)
    else if Canonical = 'modeltimeout' then
      AValue := IntToStr(AAgent.OllamaManager.ModelTimeout)
    else if Canonical = 'numctx' then
      AValue := IntToStr(AAgent.OllamaManager.NumCtx)
    else if Canonical = 'active' then
      AValue := BoolToStrValue(AAgent.OllamaManager.Active);
  end
  // Agent-owned properties
  else if Canonical = 'model' then
    AValue := AAgent.ModelName
  else if Canonical = 'defaultproject' then
    AValue := AAgent.DefaultProject
  else if Canonical = 'defaultchat' then
    AValue := AAgent.DefaultChat
  else if Canonical = 'systemprompt' then
    AValue := string(AAgent.SystemPrompt)
  else if Canonical = 'maxsteps' then
    AValue := IntToStr(AAgent.MaxSteps)
  else if Canonical = 'maxplanrequests' then
    AValue := IntToStr(AAgent.MaxPlanRequests)
  else if Canonical = 'streaming' then
    AValue := BoolToStrValue(AAgent.Streaming)
  else if Canonical = 'think' then
    AValue := ThinkModeToStr(AAgent.ThinkMode) + rsAgentConfig_ThinkModeAvailable
  else if Canonical = 'tools' then
    AValue := FormatFeatures(AAgent.EnabledTools)
  else if Canonical = 'rootpath' then
    AValue := AAgent.RootPath
  else if Canonical = 'keephistory' then
    AValue := BoolToStrValue(AAgent.KeepHistory)
  else if Canonical = 'log' then
    AValue := BoolToStrValue(AAgent.Log)
  else if Canonical = 'logtoolresult' then
    AValue := BoolToStrValue(AAgent.LogToolResult)
  else if Canonical = 'loadagentsmd' then
    AValue := BoolToStrValue(AAgent.LoadAgentsMd)
  else if Canonical = 'agentsfilename' then
    AValue := AAgent.AgentsFileName
  else if Canonical = 'allowaccesstosystem' then
    AValue := BoolToStrValue(AAgent.AllowAccessToSystem)
  else if Canonical = 'blocksensitivefiles' then
    AValue := BoolToStrValue(AAgent.BlockSensitiveFiles)
  else if Canonical = 'execcommandtimeout' then
    AValue := IntToStr(AAgent.ExecCommandTimeout)
  else if Canonical = 'maxtooloutputbytes' then
    AValue := IntToStr(AAgent.MaxToolOutputBytes)
  else if Canonical = 'previewlimit' then
    AValue := IntToStr(AAgent.PreviewLimit)
  else if Canonical = 'contextstrategy' then
    AValue := ContextStrategyToString(AAgent.ContextStrategy)
  else if Canonical = 'contextreserve' then
    AValue := IntToStr(AAgent.ContextReserve)
  else if Canonical = 'defaultproject' then
    AValue := AAgent.DefaultProject
  else if Canonical = 'defaultchat' then
    AValue := AAgent.DefaultChat
  else if Canonical = 'web.searchurl' then
    AValue := AAgent.WebOptions.SearchUrl
  else if Canonical = 'web.useragent' then
    AValue := AAgent.WebOptions.UserAgent
  else if Canonical = 'web.timeout' then
    AValue := IntToStr(AAgent.WebOptions.RequestTimeout)
  else if Canonical = 'web.maxbytes' then
    AValue := IntToStr(AAgent.WebOptions.MaxResponseBytes)
  else if Canonical = 'web.striphtml' then
    AValue := BoolToStrValue(AAgent.WebOptions.StripHtml)
  else if Canonical = 'web.blocklocalhost' then
    AValue := BoolToStrValue(AAgent.WebOptions.BlockLocalhost)
  else if Canonical = 'web.blockprivateips' then
    AValue := BoolToStrValue(AAgent.WebOptions.BlockPrivateIPs)
  else if Canonical = 'web.allowedhosts' then
  begin
    if AAgent.WebOptions.AllowedHosts.Count = 0 then
      AValue := 'none'
    else
      AValue := AAgent.WebOptions.AllowedHosts.CommaText;
  end
  else if Canonical = 'skills.searchurl' then
    AValue := AAgent.SkillsOptions.SearchUrl
  else if Canonical = 'skills.downloadurl' then
    AValue := AAgent.SkillsOptions.DownloadUrl
  else if Canonical = 'skills.useragent' then
    AValue := AAgent.SkillsOptions.UserAgent
  else if Canonical = 'skills.timeout' then
    AValue := IntToStr(AAgent.SkillsOptions.RequestTimeout)
  else if Canonical = 'skills.maxbytes' then
    AValue := IntToStr(AAgent.SkillsOptions.MaxResponseBytes)
  else if Canonical = 'skills.searchlimit' then
    AValue := IntToStr(AAgent.SkillsOptions.SearchLimit)
  else if Canonical = 'skills.detailedsearch' then
    AValue := BoolToStrValue(AAgent.SkillsOptions.DetailedSearch)
  else
  begin
    AError := Format(rsAgentConfig_ErrPropertyNotReadable, [Canonical]);
    Exit;
  end;
  Result := True;
end;

function SetAgentProperty(AAgent: TCustomOllamaAgent; const AName, AValue: string; out AError: string): boolean;
var
  Canonical, Value, FirstWord, RestValue: string;
  P, IntVal: integer;
  BoolVal: boolean;
  FeatVal: TAgentFeatures;
  ThinkModeVal: TOllamaThinkMode;
  HostParts: TStringList;
  ContextStrategyVal: TAgentContextStrategy;
begin
  Result := False;
  AError := '';
  if not Assigned(AAgent) then
  begin
    AError := rsAgentConfig_ErrNoAgent;
    Exit;
  end;
  if not FindProperty(AName, Canonical) then
  begin
    AError := Format(rsAgentConfig_ErrUnknownProperty, [AName]);
    Exit;
  end;
  Value := Trim(AValue);
  // Strip surrounding quotes for string values
  if (Length(Value) >= 2) and (Value[1] = '"') and (Value[Length(Value)] = '"') then
    Value := Copy(Value, 2, Length(Value) - 2);

  // Manager-owned properties
  if (Canonical = 'baseurl') or (Canonical = 'keepalive') or (Canonical = 'connectiontimeout') or
    (Canonical = 'requesttimeout') or (Canonical = 'pulltimeout') or (Canonical = 'modeltimeout') or
    (Canonical = 'numctx') or (Canonical = 'active') then
  begin
    if not Assigned(AAgent.OllamaManager) then
    begin
      AError := rsAgentConfig_ErrNoOllamaManager;
      Exit;
    end;
    if Canonical = 'baseurl' then
    begin
      if Trim(Value) = '' then
      begin
        AError := rsAgentConfig_ErrBaseUrlEmpty;
        Exit;
      end;
      AAgent.OllamaManager.BaseURL := Value;
    end
    else if Canonical = 'keepalive' then
    begin
      if not TryStrToInt(Value, IntVal) then
      begin
        AError := Format(rsAgentConfig_ErrInt, ['keepalive']);
        Exit;
      end;
      AAgent.OllamaManager.KeepAlive := IntVal;
    end
    else if Canonical = 'connectiontimeout' then
    begin
      if not TryStrToInt(Value, IntVal) or (IntVal < 0) then
      begin
        AError := Format(rsAgentConfig_ErrNonNegInt, ['connectiontimeout']);
        Exit;
      end;
      AAgent.OllamaManager.ConnectionTimeout := IntVal;
    end
    else if Canonical = 'requesttimeout' then
    begin
      if not TryStrToInt(Value, IntVal) or (IntVal < 0) then
      begin
        AError := Format(rsAgentConfig_ErrNonNegInt, ['requesttimeout']);
        Exit;
      end;
      AAgent.OllamaManager.RequestTimeout := IntVal;
    end
    else if Canonical = 'pulltimeout' then
    begin
      if not TryStrToInt(Value, IntVal) or (IntVal < 0) then
      begin
        AError := Format(rsAgentConfig_ErrNonNegInt, ['pulltimeout']);
        Exit;
      end;
      AAgent.OllamaManager.PullTimeout := IntVal;
    end
    else if Canonical = 'modeltimeout' then
    begin
      if not TryStrToInt(Value, IntVal) or (IntVal < 0) then
      begin
        AError := Format(rsAgentConfig_ErrNonNegInt, ['modeltimeout']);
        Exit;
      end;
      AAgent.OllamaManager.ModelTimeout := IntVal;
    end
    else if Canonical = 'numctx' then
    begin
      if not TryStrToInt(Value, IntVal) or (IntVal < 0) then
      begin
        AError := Format(rsAgentConfig_ErrNonNegInt, ['numctx']);
        Exit;
      end;
      AAgent.OllamaManager.NumCtx := IntVal;
      AAgent.ContextTotal := IntVal;
    end
    else if Canonical = 'active' then
    begin
      if not ParseBoolValue(Value, BoolVal) then
      begin
        AError := Format(rsAgentConfig_ErrBoolValue, ['active']);
        Exit;
      end;
      AAgent.OllamaManager.Active := BoolVal;
    end;
  end
  // Agent-owned properties
  else if Canonical = 'model' then
    AAgent.ModelName := Value
  else if Canonical = 'defaultproject' then
    AAgent.DefaultProject := Value
  else if Canonical = 'defaultchat' then
    AAgent.DefaultChat := Value
  else if Canonical = 'systemprompt' then
  begin
    // Support "from <file>" form for multiline prompts
    P := Pos(' ', Value);
    if P > 0 then
    begin
      FirstWord := LowerCase(Copy(Value, 1, P - 1));
      RestValue := Trim(Copy(Value, P + 1, MaxInt));
    end
    else
    begin
      FirstWord := LowerCase(Value);
      RestValue := '';
    end;
    if FirstWord = 'from' then
    begin
      if (Length(RestValue) >= 2) and (RestValue[1] = '"') and (RestValue[Length(RestValue)] = '"') then
        RestValue := Copy(RestValue, 2, Length(RestValue) - 2);
      if RestValue = '' then
      begin
        AError := rsAgentConfig_ErrSystemPromptUsage;
        Exit;
      end;
      if not FileExists(RestValue) then
      begin
        AError := Format(rsAgentConfig_ErrFileNotFound, [RestValue]);
        Exit;
      end;
      try
        with TStringList.Create do
        try
          LoadFromFile(RestValue);
          AAgent.SystemPrompt := Text;
        finally
          Free;
        end;
      except
        on E: Exception do
        begin
          AError := Format(rsAgentConfig_ErrReadError, [E.Message]);
          Exit;
        end;
      end;
    end
    else
      AAgent.SystemPrompt := Value;
  end
  else if Canonical = 'maxsteps' then
  begin
    if not TryStrToInt(Value, IntVal) or (IntVal < 0) then
    begin
      AError := Format(rsAgentConfig_ErrNonNegInt, ['maxsteps']);
      Exit;
    end;
    AAgent.MaxSteps := IntVal;
  end
  else if Canonical = 'maxplanrequests' then
  begin
    if not TryStrToInt(Value, IntVal) or (IntVal < 0) then
    begin
      AError := Format(rsAgentConfig_ErrNonNegInt, ['maxplanrequests']);
      Exit;
    end;
    AAgent.MaxPlanRequests := IntVal;
  end
  else if Canonical = 'streaming' then
  begin
    if not ParseBoolValue(Value, BoolVal) then
    begin
      AError := Format(rsAgentConfig_ErrBoolValue, ['streaming']);
      Exit;
    end;
    AAgent.Streaming := BoolVal;
  end
  else if Canonical = 'think' then
  begin
    if not ParseThinkMode(Value, ThinkModeVal) then
    begin
      AError := rsAgentConfig_ErrThinkMode;
      Exit;
    end;
    AAgent.ThinkMode := ThinkModeVal;
  end
  else if Canonical = 'tools' then
  begin
    if not ParseFeatures(Value, FeatVal, AError) then
      Exit;
    AAgent.EnabledTools := FeatVal;
  end
  else if Canonical = 'rootpath' then
    AAgent.RootPath := Value
  else if Canonical = 'keephistory' then
  begin
    if not ParseBoolValue(Value, BoolVal) then
    begin
      AError := Format(rsAgentConfig_ErrBoolValue, ['keephistory']);
      Exit;
    end;
    AAgent.KeepHistory := BoolVal;
  end
  else if Canonical = 'log' then
  begin
    if not ParseBoolValue(Value, BoolVal) then
    begin
      AError := Format(rsAgentConfig_ErrBoolValue, ['log']);
      Exit;
    end;
    AAgent.Log := BoolVal;
  end
  else if Canonical = 'logtoolresult' then
  begin
    if not ParseBoolValue(Value, BoolVal) then
    begin
      AError := Format(rsAgentConfig_ErrBoolValue, ['logtoolresult']);
      Exit;
    end;
    AAgent.LogToolResult := BoolVal;
  end
  else if Canonical = 'loadagentsmd' then
  begin
    if not ParseBoolValue(Value, BoolVal) then
    begin
      AError := Format(rsAgentConfig_ErrBoolValue, ['loadagentsmd']);
      Exit;
    end;
    AAgent.LoadAgentsMd := BoolVal;
  end
  else if Canonical = 'agentsfilename' then
  begin
    if Value = '' then
    begin
      AError := rsAgentConfig_ErrAgentsFileNameEmpty;
      Exit;
    end;
    AAgent.AgentsFileName := Value;
  end
  else if Canonical = 'allowaccesstosystem' then
  begin
    if not ParseBoolValue(Value, BoolVal) then
    begin
      AError := Format(rsAgentConfig_ErrBoolValue, ['allowaccesstosystem']);
      Exit;
    end;
    AAgent.AllowAccessToSystem := BoolVal;
  end
  else if Canonical = 'blocksensitivefiles' then
  begin
    if not ParseBoolValue(Value, BoolVal) then
    begin
      AError := Format(rsAgentConfig_ErrBoolValue, ['blocksensitivefiles']);
      Exit;
    end;
    AAgent.BlockSensitiveFiles := BoolVal;
  end
  else if Canonical = 'execcommandtimeout' then
  begin
    if not TryStrToInt(Value, IntVal) or (IntVal < 0) then
    begin
      AError := Format(rsAgentConfig_ErrNonNegInt, ['execcommandtimeout']);
      Exit;
    end;
    AAgent.ExecCommandTimeout := IntVal;
  end
  else if Canonical = 'maxtooloutputbytes' then
  begin
    if not TryStrToInt(Value, IntVal) or (IntVal < 1) or (IntVal > 16 * 1024 * 1024) then
    begin
      AError := rsAgentConfig_ErrMaxToolOutputBytes;
      Exit;
    end;
    AAgent.MaxToolOutputBytes := IntVal;
  end
  else if Canonical = 'previewlimit' then
  begin
    if not TryStrToInt(Value, IntVal) or (IntVal < 0) or ((IntVal > 0) and (IntVal < 5)) then
    begin
      AError := rsAgentConfig_ErrPreviewLimit;
      Exit;
    end;
    AAgent.PreviewLimit := IntVal;
  end
  else if Canonical = 'contextstrategy' then
  begin
    if not TryStrToContextStrategy(Value, ContextStrategyVal) then
    begin
      AError := rsAgentConfig_ErrContextStrategy;
      Exit;
    end;
    AAgent.ContextStrategy := ContextStrategyVal;
  end
  else if Canonical = 'contextreserve' then
  begin
    if not TryStrToInt(Value, IntVal) or (IntVal < 0) then
    begin
      AError := rsAgentConfig_ErrContextReserve;
      Exit;
    end;
    AAgent.ContextReserve := IntVal;
  end
  else if Canonical = 'defaultproject' then
    AAgent.DefaultProject := Value
  else if Canonical = 'defaultchat' then
    AAgent.DefaultChat := Value
  else if Canonical = 'web.searchurl' then
    AAgent.WebOptions.SearchUrl := Value
  else if Canonical = 'web.useragent' then
    AAgent.WebOptions.UserAgent := Value
  else if Canonical = 'web.timeout' then
  begin
    if not TryStrToInt(Value, IntVal) or (IntVal < 0) then
    begin
      AError := Format(rsAgentConfig_ErrNonNegInt, ['web.timeout']);
      Exit;
    end;
    AAgent.WebOptions.RequestTimeout := IntVal;
  end
  else if Canonical = 'web.maxbytes' then
  begin
    if not TryStrToInt(Value, IntVal) or (IntVal <= 0) then
    begin
      AError := Format(rsAgentConfig_ErrPosInt, ['web.maxbytes']);
      Exit;
    end;
    AAgent.WebOptions.MaxResponseBytes := IntVal;
  end
  else if Canonical = 'web.striphtml' then
  begin
    if not ParseBoolValue(Value, BoolVal) then
    begin
      AError := Format(rsAgentConfig_ErrBoolValue, ['web.striphtml']);
      Exit;
    end;
    AAgent.WebOptions.StripHtml := BoolVal;
  end
  else if Canonical = 'web.blocklocalhost' then
  begin
    if not ParseBoolValue(Value, BoolVal) then
    begin
      AError := Format(rsAgentConfig_ErrBoolValue, ['web.blocklocalhost']);
      Exit;
    end;
    AAgent.WebOptions.BlockLocalhost := BoolVal;
  end
  else if Canonical = 'web.blockprivateips' then
  begin
    if not ParseBoolValue(Value, BoolVal) then
    begin
      AError := Format(rsAgentConfig_ErrBoolValue, ['web.blockprivateips']);
      Exit;
    end;
    AAgent.WebOptions.BlockPrivateIPs := BoolVal;
  end
  else if Canonical = 'web.allowedhosts' then
  begin
    if (LowerCase(Value) = 'none') or (Value = '') then
      AAgent.WebOptions.AllowedHosts.Clear
    else
    begin
      HostParts := TStringList.Create;
      try
        HostParts.Delimiter := ',';
        HostParts.StrictDelimiter := True;
        HostParts.DelimitedText := Value;
        AAgent.WebOptions.AllowedHosts.Assign(HostParts);
      finally
        HostParts.Free;
      end;
    end;
  end
  else if Canonical = 'skills.searchurl' then
  begin
    if Pos('{query}', Value) = 0 then
    begin
      AError := rsAgentConfig_ErrSkillsSearchUrl;
      Exit;
    end;
    AAgent.SkillsOptions.SearchUrl := Value;
  end
  else if Canonical = 'skills.downloadurl' then
  begin
    if (Pos('{owner}', Value) = 0) or (Pos('{repository}', Value) = 0) or (Pos('{skill}', Value) = 0) then
    begin
      AError := rsAgentConfig_ErrSkillsDownloadUrl;
      Exit;
    end;
    AAgent.SkillsOptions.DownloadUrl := Value;
  end
  else if Canonical = 'skills.useragent' then
    AAgent.SkillsOptions.UserAgent := Value
  else if Canonical = 'skills.timeout' then
  begin
    if not TryStrToInt(Value, IntVal) or (IntVal <= 0) then
    begin
      AError := Format(rsAgentConfig_ErrPosInt, ['skills.timeout']);
      Exit;
    end;
    AAgent.SkillsOptions.RequestTimeout := IntVal;
  end
  else if Canonical = 'skills.maxbytes' then
  begin
    if not TryStrToInt(Value, IntVal) or (IntVal <= 0) then
    begin
      AError := Format(rsAgentConfig_ErrPosInt, ['skills.maxbytes']);
      Exit;
    end;
    AAgent.SkillsOptions.MaxResponseBytes := IntVal;
  end
  else if Canonical = 'skills.searchlimit' then
  begin
    if not TryStrToInt(Value, IntVal) or (IntVal < 1) or (IntVal > 100) then
    begin
      AError := rsAgentConfig_ErrSkillsSearchLimit;
      Exit;
    end;
    AAgent.SkillsOptions.SearchLimit := IntVal;
  end
  else if Canonical = 'skills.detailedsearch' then
  begin
    if not ParseBoolValue(Value, BoolVal) then
    begin
      AError := Format(rsAgentConfig_ErrBoolValue, ['skills.detailedsearch']);
      Exit;
    end;
    AAgent.SkillsOptions.DetailedSearch := BoolVal;
  end
  else
  begin
    AError := Format(rsAgentConfig_ErrPropertyNotWritable, [Canonical]);
    Exit;
  end;
  Result := True;
end;

function GetTermProperty(ATermManager: TCustomTermManager; const AName: string; out AValue, AError: string): boolean;
var
  N, Role, LineText: string;
  T: TStringList;
  I, P: integer;
  Formatter: TConsoleTextFormatter;

// Formats a foreground/background color pair
  function PairValue(const APair: TConsoleColorPair): string;
  begin
    Result := Format(rsAgentConfig_PairValue, [TermColorName(APair.Foreground), TermColorName(APair.Background)]);
  end;

begin
  Result := False;
  AValue := string.Empty;
  AError := string.Empty;

  if not Assigned(ATermManager) then
  begin
    AError := rsAgentConfig_ErrNoTermManager;
    Exit;
  end;

  N := LowerCase(Trim(AName));

  if (N = 'color') or (Copy(N, 1, 6) = 'color ') then
  begin
    Role := Trim(Copy(N, 7, MaxInt));

    T := TStringList.Create;
    try
      T.Add(rsAgentConfig_SectionTerminalColors + ':');
      T.Add('defaulttext ' + TermColorName(ATermManager.Colors.DefaultText));
      T.Add('thinkingtext ' + TermColorName(ATermManager.Colors.ThinkingText));
      T.Add('plantext ' + TermColorName(ATermManager.Colors.PlanText));
      T.Add('plancompleted ' + TermColorName(ATermManager.Colors.PlanCompleted));
      T.Add('planbadge ' + PairValue(ATermManager.Colors.PlanBadge));
      T.Add('welcomebadge ' + PairValue(ATermManager.Colors.WelcomeBadge));
      T.Add('thinkingbadge ' + PairValue(ATermManager.Colors.ThinkingBadge));
      T.Add('errorbadge ' + PairValue(ATermManager.Colors.ErrorBadge));
      T.Add('warnbadge ' + PairValue(ATermManager.Colors.WarnBadge));
      T.Add('agentdonebadge ' + PairValue(ATermManager.Colors.AgentDoneBadge));
      T.Add('promptinput ' + PairValue(ATermManager.Colors.PromptInput));
      T.Add('log ' + PairValue(ATermManager.Colors.Log));
      T.Add('markdown.marker ' + TermColorName(ATermManager.Colors.Markdown.Marker));
      T.Add('markdown.bold ' + TermColorName(ATermManager.Colors.Markdown.Bold));
      T.Add('markdown.italic ' + TermColorName(ATermManager.Colors.Markdown.Italic));
      T.Add('markdown.strikethrough ' + TermColorName(ATermManager.Colors.Markdown.Strikethrough));
      T.Add('markdown.inlinecode ' + TermColorName(ATermManager.Colors.Markdown.InlineCode));
      T.Add('markdown.highlight ' + TermColorName(ATermManager.Colors.Markdown.Highlight));
      T.Add('markdown.heading ' + TermColorName(ATermManager.Colors.Markdown.Heading));
      T.Add('markdown.quote ' + TermColorName(ATermManager.Colors.Markdown.Quote));
      T.Add('markdown.listmarker ' + TermColorName(ATermManager.Colors.Markdown.ListMarker));
      T.Add('markdown.linktext ' + TermColorName(ATermManager.Colors.Markdown.LinkText));
      T.Add('markdown.linkurl ' + TermColorName(ATermManager.Colors.Markdown.LinkUrl));
      T.Add('markdown.fencedcode ' + TermColorName(ATermManager.Colors.Markdown.FencedCode));
      T.Add('tooloutput.badge ' + PairValue(ATermManager.Colors.ToolOutput.ToolBadge));
      T.Add('tooloutput.readop ' + PairValue(ATermManager.Colors.ToolOutput.ToolReadOp));
      T.Add('tooloutput.writeop ' + PairValue(ATermManager.Colors.ToolOutput.ToolWriteOp));
      T.Add('tooloutput.key ' + TermColorName(ATermManager.Colors.ToolOutput.Key));
      T.Add('tooloutput.value ' + TermColorName(ATermManager.Colors.ToolOutput.Value));
      T.Add('tooloutput.stringvalue ' + TermColorName(ATermManager.Colors.ToolOutput.StringValue));
      T.Add('tooloutput.content ' + TermColorName(ATermManager.Colors.ToolOutput.Content));
      T.Add('tooloutput.previewadded ' + PairValue(ATermManager.Colors.ToolOutput.PreviewAdded));
      T.Add('tooloutput.previewremoved ' + PairValue(ATermManager.Colors.ToolOutput.PreviewRemoved));
      T.Add('tooloutput.previewlinenumber ' + PairValue(ATermManager.Colors.ToolOutput.PreviewLineNumber));
      T.Add('tooloutput.previewaddedmarker ' + PairValue(ATermManager.Colors.ToolOutput.PreviewAddedMarker));
      T.Add('tooloutput.previewremovedmarker ' + PairValue(ATermManager.Colors.ToolOutput.PreviewRemovedMarker));
      T.Add('tooloutput.previewtext ' + TermColorName(ATermManager.Colors.ToolOutput.PreviewText));

      if Role = string.Empty then
      begin
        Formatter := TConsoleTextFormatter.Create;
        try
          Formatter.AddHeader(rsAgentConfig_SectionTerminalColors);

          for I := 1 to T.Count - 1 do
          begin
            LineText := T[I];
            P := Pos(' ', LineText);
            if P > 0 then
              Formatter.AddRow(Copy(LineText, 1, P - 1), Trim(Copy(LineText, P + 1, MaxInt)));
          end;

          Formatter.Finish;
          AValue := Formatter.Lines.Text;
        finally
          Formatter.Free;
        end;
      end
      else
      begin
        for I := 1 to T.Count - 1 do
        begin
          LineText := T[I];
          P := Pos(' ', LineText);
          if P > 0 then
          begin
            if SameText(Copy(LineText, 1, P - 1), Role) then
            begin
              AValue := Trim(Copy(LineText, P + 1, MaxInt));
              Result := True;
              Exit;
            end;
          end;
        end;

        AError := Format(rsAgentConfig_ErrUnknownTermColor, [Role]);
        Exit;
      end;
    finally
      T.Free;
    end;

    Result := True;
    Exit;
  end;

  if N = 'language' then
    AValue := ATermManager.Language
  else if N = 'path' then
    AValue := ATermManager.EffectivePath
  else if N = 'shell' then
    AValue := ATermManager.ShellExec
  else if N = 'cursor' then
  begin
    AValue := LowerCase(Copy(GetEnumName(TypeInfo(TTermCursorStyle), Ord(ATermManager.CursorStyle)), 4, MaxInt));

    {$IFDEF WINDOWS}
    AValue := AValue + rsAgentConfig_CursorAvailableWin;
    {$ELSE}
    AValue := AValue + rsAgentConfig_CursorAvailableUnix;
    {$ENDIF}
  end
  else if N = 'showthinking' then
    AValue := BoolToStr(ATermManager.ShowThinking, 'on', 'off')
  else if N = 'keepscrollposition' then
    AValue := BoolToStr(ATermManager.KeepScrollPosition, 'on', 'off')
  else if N = 'showagentstats' then
    AValue := BoolToStr(ATermManager.ShowAgentStats, 'on', 'off')
  else if N = 'showtooloutput' then
    AValue := BoolToStr(ATermManager.ShowToolOutput, 'on', 'off')
  else if N = 'showtoolwrite' then
    AValue := BoolToStr(ATermManager.ShowToolWrite, 'on', 'off')
  else if N = 'showtoolread' then
    AValue := BoolToStr(ATermManager.ShowToolRead, 'on', 'off')
  else if N = 'previewreadlimit' then
    AValue := IntToStr(ATermManager.PreviewReadLimit)
  else if N = 'agentstatsformat' then
    AValue := ATermManager.AgentStatsFormat
  else if N = 'toolcall' then
    AValue := ATermManager.ToolCall
  else if N = 'thinkinglabel' then
    AValue := ATermManager.ThinkingLabel
  else if N = 'prompt' then
    AValue := ATermManager.Prompt
  else if N = 'commandtimeout' then
    AValue := IntToStr(ATermManager.CommandTimeout)
  else if N = 'escdelay' then
    AValue := IntToStr(ATermManager.EscDelay)
  else
  begin
    AError := Format(rsAgentConfig_ErrUnknownTermProperty, [AName]);
    Exit;
  end;

  Result := True;
end;

function SetTermProperty(ATermManager: TCustomTermManager; const AName, AValue: string; out AError: string): boolean;
var
  N: string;
  IntVal: integer;
  I: integer;
  BoolVal: boolean;
  V: string;
  ColorVal: TConsoleColor;
  Parts: TStringList;
  Role, Part: string;
  Pair: TConsoleColorPair;
begin
  Result := False;
  AError := string.Empty;

  if not Assigned(ATermManager) then
  begin
    AError := rsAgentConfig_ErrNoTermManager;
    Exit;
  end;

  N := LowerCase(Trim(AName));

  // Preserve trailing spaces in the prompt template
  if N = 'prompt' then
    V := TrimLeft(AValue)
  else
    V := Trim(AValue);

  // Strip surrounding quotes for string values
  if (Length(V) >= 2) and (V[1] = '"') and (V[Length(V)] = '"') then
    V := Copy(V, 2, Length(V) - 2);

  if N = 'language' then
  begin
    if Length(V) <> 2 then
    begin
      AError := Format(rsAgentConfig_ErrUnknownTermProperty, [V]);
      Exit;
    end;

    // Check that the requested language is available
    for I := 0 to ATermManager.Languages.Count - 1 do
      if SameText(ATermManager.Languages.Names[I], V) then
        Break;

    if I >= ATermManager.Languages.Count then
    begin
      AError := Format(rsAgentConfig_ErrUnknownTermProperty, [V]);
      Exit;
    end;

    ATermManager.Language := V;
  end
  else if N = 'path' then
  begin
    if V = string.Empty then
    begin
      AError := rsAgentConfig_ErrTermPathEmpty;
      Exit;
    end;
    ATermManager.Path := V;
  end
  else if N = 'shell' then
  begin
    if V = string.Empty then
    begin
      AError := rsAgentConfig_ErrTermShellEmpty;
      Exit;
    end;
    ATermManager.ShellExec := V;
  end
  else if N = 'cursor' then
  begin
    IntVal := GetEnumValue(TypeInfo(TTermCursorStyle), 'tcs' + V);

    if IntVal < 0 then
    begin
      AError := rsAgentConfig_ErrTermCursor;
      Exit;
    end;

    {$IFNDEF WINDOWS}
    if IntVal = Ord(tcsThickUnderline) then
    begin
      AError := rsAgentConfig_ErrTermThickUnderline;
      Exit;
    end;
    {$ENDIF}

    ATermManager.CursorStyle := TTermCursorStyle(IntVal);
  end
  else if (N = 'showthinking') or (N = 'keepscrollposition') or (N = 'showagentstats') or (N = 'showtooloutput') or
    (N = 'showtoolwrite') or (N = 'showtoolread') then
  begin
    if not ParseBoolValue(V, BoolVal) then
    begin
      AError := Format(rsAgentConfig_ErrBoolValue, ['term.' + N]);
      Exit;
    end;

    if N = 'showthinking' then
      ATermManager.ShowThinking := BoolVal
    else if N = 'keepscrollposition' then
      ATermManager.KeepScrollPosition := BoolVal
    else if N = 'showagentstats' then
      ATermManager.ShowAgentStats := BoolVal
    else if N = 'showtooloutput' then
      ATermManager.ShowToolOutput := BoolVal
    else if N = 'showtoolwrite' then
      ATermManager.ShowToolWrite := BoolVal
    else
      ATermManager.ShowToolRead := BoolVal;
  end
  else if N = 'previewreadlimit' then
  begin
    if not TryStrToInt(V, IntVal) or (IntVal < 0) or ((IntVal > 0) and (IntVal < 5)) then
    begin
      AError := rsAgentConfig_ErrTermPreviewReadLimit;
      Exit;
    end;
    ATermManager.PreviewReadLimit := IntVal;
  end
  else if N = 'agentstatsformat' then
  begin
    if V = string.Empty then
    begin
      AError := rsAgentConfig_ErrTermAgentStatsFormatEmpty;
      Exit;
    end;
    ATermManager.AgentStatsFormat := V;
  end
  else if N = 'toolcall' then
  begin
    if V = string.Empty then
    begin
      AError := rsAgentConfig_ErrTermToolCallEmpty;
      Exit;
    end;
    ATermManager.ToolCall := V;
  end
  else if N = 'thinkinglabel' then
  begin
    if V = string.Empty then
    begin
      AError := rsAgentConfig_ErrTermThinkingLabelEmpty;
      Exit;
    end;
    ATermManager.ThinkingLabel := V;
  end
  else if N = 'prompt' then
  begin
    if V = string.Empty then
    begin
      AError := rsAgentConfig_ErrTermPromptEmpty;
      Exit;
    end;
    ATermManager.Prompt := V;
  end
  else if N = 'color' then
  begin
    Parts := TStringList.Create;
    try
      Parts.Delimiter := ' ';
      Parts.StrictDelimiter := True;
      Parts.DelimitedText := StringReplace(V, #9, ' ', [rfReplaceAll]);

      if (Parts.Count <> 2) and (Parts.Count <> 3) then
      begin
        AError := rsAgentConfig_ErrTermColorUsage;
        Exit;
      end;

      Role := LowerCase(Parts[0]);
      Pair := nil;

      // Normalize foreground/background aliases
      if Parts.Count >= 3 then
      begin
        Part := LowerCase(Parts[1]);
        if Part = 'fg' then
          Parts[1] := 'foreground'
        else if Part = 'bg' then
          Parts[1] := 'background';
      end;

      // Markdown colors use a single foreground color
      if Copy(Role, 1, 8) = 'markdown' then
      begin
        if (Parts.Count <> 2) or not TryParseTermColor(Parts[1], ColorVal) then
        begin
          AError := rsAgentConfig_ErrTermColorMarkdownUsage;
          Exit;
        end;

        if Role = 'markdown.marker' then
          ATermManager.Colors.Markdown.Marker := ColorVal
        else if Role = 'markdown.bold' then
          ATermManager.Colors.Markdown.Bold := ColorVal
        else if Role = 'markdown.italic' then
          ATermManager.Colors.Markdown.Italic := ColorVal
        else if Role = 'markdown.strikethrough' then
          ATermManager.Colors.Markdown.Strikethrough := ColorVal
        else if Role = 'markdown.inlinecode' then
          ATermManager.Colors.Markdown.InlineCode := ColorVal
        else if Role = 'markdown.fencedcode' then
          ATermManager.Colors.Markdown.FencedCode := ColorVal
        else if Role = 'markdown.highlight' then
          ATermManager.Colors.Markdown.Highlight := ColorVal
        else if Role = 'markdown.heading' then
          ATermManager.Colors.Markdown.Heading := ColorVal
        else if Role = 'markdown.quote' then
          ATermManager.Colors.Markdown.Quote := ColorVal
        else if Role = 'markdown.listmarker' then
          ATermManager.Colors.Markdown.ListMarker := ColorVal
        else if Role = 'markdown.linktext' then
          ATermManager.Colors.Markdown.LinkText := ColorVal
        else if Role = 'markdown.linkurl' then
          ATermManager.Colors.Markdown.LinkUrl := ColorVal
        else
        begin
          AError := Format(rsAgentConfig_ErrUnknownMarkdownRole, [Role]);
          Exit;
        end;

        Result := True;
        Exit;
      end;

      // Tool output colors include single colors and foreground/background pairs
      if Copy(Role, 1, 11) = 'tooloutput.' then
      begin
        if Role = 'tooloutput.key' then
        begin
          if (Parts.Count <> 2) or not TryParseTermColor(Parts[1], ColorVal) then
          begin
            AError := Format(rsAgentConfig_ErrTermColorToolOutputUsage, ['tooloutput.key']);
            Exit;
          end;
          ATermManager.Colors.ToolOutput.Key := ColorVal;
        end
        else if Role = 'tooloutput.value' then
        begin
          if (Parts.Count <> 2) or not TryParseTermColor(Parts[1], ColorVal) then
          begin
            AError := Format(rsAgentConfig_ErrTermColorToolOutputUsage, ['tooloutput.value']);
            Exit;
          end;
          ATermManager.Colors.ToolOutput.Value := ColorVal;
        end
        else if Role = 'tooloutput.stringvalue' then
        begin
          if (Parts.Count <> 2) or not TryParseTermColor(Parts[1], ColorVal) then
          begin
            AError := Format(rsAgentConfig_ErrTermColorToolOutputUsage, ['tooloutput.stringvalue']);
            Exit;
          end;
          ATermManager.Colors.ToolOutput.StringValue := ColorVal;
        end
        else if Role = 'tooloutput.content' then
        begin
          if (Parts.Count <> 2) or not TryParseTermColor(Parts[1], ColorVal) then
          begin
            AError := Format(rsAgentConfig_ErrTermColorToolOutputUsage, ['tooloutput.content']);
            Exit;
          end;
          ATermManager.Colors.ToolOutput.Content := ColorVal;
        end
        else
        begin
          if Parts.Count <> 3 then
          begin
            AError := Format(rsAgentConfig_ErrTermColorToolOutputUsage, [Role]);
            Exit;
          end;

          if not TryParseTermColor(Parts[2], ColorVal) then
          begin
            AError := rsAgentConfig_ErrInvalidColorName;
            Exit;
          end;

          if Role = 'tooloutput.badge' then
            Pair := ATermManager.Colors.ToolOutput.ToolBadge
          else if Role = 'tooloutput.readop' then
            Pair := ATermManager.Colors.ToolOutput.ToolReadOp
          else if Role = 'tooloutput.writeop' then
            Pair := ATermManager.Colors.ToolOutput.ToolWriteOp
          else if Role = 'tooloutput.previewadded' then
            Pair := ATermManager.Colors.ToolOutput.PreviewAdded
          else if Role = 'tooloutput.previewremoved' then
            Pair := ATermManager.Colors.ToolOutput.PreviewRemoved
          else if Role = 'tooloutput.previewlinenumber' then
            Pair := ATermManager.Colors.ToolOutput.PreviewLineNumber
          else if Role = 'tooloutput.previewaddedmarker' then
            Pair := ATermManager.Colors.ToolOutput.PreviewAddedMarker
          else if Role = 'tooloutput.previewremovedmarker' then
            Pair := ATermManager.Colors.ToolOutput.PreviewRemovedMarker
          else
          begin
            AError := Format(rsAgentConfig_ErrUnknownToolOutputRole, [Role]);
            Exit;
          end;

          Part := LowerCase(Parts[1]);
          if Part = 'foreground' then
            Pair.Foreground := ColorVal
          else if Part = 'background' then
            Pair.Background := ColorVal
          else
          begin
            AError := rsAgentConfig_ErrColorExpectedFgBg;
            Exit;
          end;
        end;

        Result := True;
        Exit;
      end;

      if Parts.Count = 2 then
      begin
        if not TryParseTermColor(Parts[1], ColorVal) then
        begin
          AError := rsAgentConfig_ErrInvalidColorName;
          Exit;
        end;

        if Role = 'defaulttext' then
          ATermManager.Colors.DefaultText := ColorVal
        else if Role = 'thinkingtext' then
          ATermManager.Colors.ThinkingText := ColorVal
        else if Role = 'plantext' then
          ATermManager.Colors.PlanText := ColorVal
        else if Role = 'plancompleted' then
          ATermManager.Colors.PlanCompleted := ColorVal
        else if Role = 'tooloutput.previewtext' then
          ATermManager.Colors.ToolOutput.PreviewText := ColorVal
        else
        begin
          AError := rsAgentConfig_ErrColorNeedsFgBg;
          Exit;
        end;
      end
      else
      begin
        Part := LowerCase(Parts[1]);

        if not TryParseTermColor(Parts[2], ColorVal) then
        begin
          AError := rsAgentConfig_ErrInvalidColorName;
          Exit;
        end;

        if Role = 'welcomebadge' then
          Pair := ATermManager.Colors.WelcomeBadge
        else if Role = 'thinkingbadge' then
          Pair := ATermManager.Colors.ThinkingBadge
        else if Role = 'errorbadge' then
          Pair := ATermManager.Colors.ErrorBadge
        else if Role = 'warnbadge' then
          Pair := ATermManager.Colors.WarnBadge
        else if Role = 'agentdonebadge' then
          Pair := ATermManager.Colors.AgentDoneBadge
        else if Role = 'promptinput' then
          Pair := ATermManager.Colors.PromptInput
        else if Role = 'log' then
          Pair := ATermManager.Colors.Log
        else if Role = 'planbadge' then
          Pair := ATermManager.Colors.PlanBadge
        else
        begin
          AError := Format(rsAgentConfig_ErrUnknownColorRole, [Role]);
          Exit;
        end;

        if Part = 'foreground' then
          Pair.Foreground := ColorVal
        else if Part = 'background' then
          Pair.Background := ColorVal
        else
        begin
          AError := rsAgentConfig_ErrColorExpectedFgBg;
          Exit;
        end;
      end;
    finally
      Parts.Free;
    end;
  end
  else if N = 'commandtimeout' then
  begin
    if not TryStrToInt(V, IntVal) or (IntVal < 0) then
    begin
      AError := Format(rsAgentConfig_ErrNonNegInt, ['term.commandtimeout']);
      Exit;
    end;
    ATermManager.CommandTimeout := IntVal;
  end
  else if N = 'escdelay' then
  begin
    if not TryStrToInt(V, IntVal) or (IntVal < 0) then
    begin
      AError := Format(rsAgentConfig_ErrNonNegInt, ['term.escdelay']);
      Exit;
    end;
    ATermManager.EscDelay := IntVal;
    ATermManager.ResetEscPending;
  end
  else
  begin
    AError := Format(rsAgentConfig_ErrUnknownTermProperty, [AName]);
    Exit;
  end;

  Result := True;
end;

end.
