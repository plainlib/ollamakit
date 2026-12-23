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
  OllamaAgent,
  OllamaManager,
  TermManager,
  OllamaUtils,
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
    Description: string;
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

  PROPERTIES: array[0..40] of TAgentPropertyInfo = (
    // OllamaManager settings, saved
    (Name: 'baseurl'; Aliases: 'url,ollama.url'; Kind: apkString;
    Description: 'Ollama server URL (example: http://localhost:11434)'; Runtime: False),
    (Name: 'keepalive'; Aliases: 'ollama.keepalive'; Kind: apkInteger;
    Description: 'How long to keep model loaded, -1 forever, 0 unload'; Runtime: False),
    (Name: 'connectiontimeout'; Aliases: 'ollama.connectiontimeout'; Kind: apkInteger;
    Description: 'Connection timeout in ms'; Runtime: False),
    (Name: 'requesttimeout'; Aliases: 'ollama.timeout,requesttimeout'; Kind: apkInteger;
    Description: 'OllamaManager default request timeout in ms'; Runtime: False),
    (Name: 'pulltimeout'; Aliases: 'ollama.pulltimeout'; Kind: apkInteger;
    Description: 'Pull operation timeout in ms, 0 means no limit'; Runtime: False),
    (Name: 'modeltimeout'; Aliases: 'ollama.modeltimeout'; Kind: apkInteger;
    Description: 'Model load and unload timeout in ms'; Runtime: False),
    // OllamaManager runtime-only
    (Name: 'numctx'; Aliases: 'context,ollama.numctx'; Kind: apkInteger;
    Description: 'Context window override, 0 means use model default'; Runtime: True),
    (Name: 'active'; Aliases: 'ollama.active'; Kind: apkBoolean;
    Description: 'Enable background refresh and connection'; Runtime: True),
    // OllamaAgent settings, saved
    (Name: 'model'; Aliases: 'modelname'; Kind: apkString;
    Description: 'Ollama model name (example: flint:40b)'; Runtime: False),
    (Name: 'systemprompt'; Aliases: 'prompt,sysprompt'; Kind: apkText;
    Description: 'System message, use "set systemprompt from <file>" for multiline'; Runtime: False),
    (Name: 'maxsteps'; Aliases: 'steps'; Kind: apkInteger;
    Description: 'Maximum iterations per run, 0 for unlimited'; Runtime: False),
    (Name: 'maxplanrequests'; Aliases: 'planrequests'; Kind: apkInteger;
    Description: 'Maximum model requests in planning mode, 0 for unlimited'; Runtime: False),
    (Name: 'streaming'; Aliases: ''; Kind: apkBoolean;
    Description: 'Stream content and thinking in real time'; Runtime: False),
    (Name: 'think'; Aliases: 'thinkmode'; Kind: apkThinkMode;
    Description: 'Model thinking mode: default, on, off, low, medium, high'; Runtime: False),
    (Name: 'tools'; Aliases: 'enabledtools'; Kind: apkFeatureSet;
    Description: 'Comma separated: filetools, exec, git, interactive, finish, web, plan, all, none'; Runtime: False),
    (Name: 'rootpath'; Aliases: 'root'; Kind: apkString;
    Description: 'Sandbox directory for file tools'; Runtime: False),
    (Name: 'keephistory'; Aliases: 'persist'; Kind: apkBoolean;
    Description: 'Persist messages between runs'; Runtime: False),
    (Name: 'log'; Aliases: ''; Kind: apkBoolean;
    Description: 'Log every step to stderr'; Runtime: False),
    (Name: 'logtoolresult'; Aliases: ''; Kind: apkBoolean;
    Description: 'Log tool results'; Runtime: False),
    (Name: 'loadagentsmd'; Aliases: ''; Kind: apkBoolean;
    Description: 'Load AGENTS.md instructions'; Runtime: False),
    (Name: 'agentsfilename'; Aliases: ''; Kind: apkString;
    Description: 'Instructions file name'; Runtime: False),
    (Name: 'allowaccesstosystem'; Aliases: ''; Kind: apkBoolean;
    Description: 'Allow file access outside RootPath'; Runtime: False),
    (Name: 'blocksensitivefiles'; Aliases: ''; Kind: apkBoolean;
    Description: 'Block access to sensitive files'; Runtime: False),
    (Name: 'execcommandtimeout'; Aliases: 'agent.execcommandtimeout'; Kind: apkInteger;
    Description: 'Shell command timeout in ms, 0 means no limit'; Runtime: False),
    (Name: 'maxtooloutputbytes'; Aliases: ''; Kind: apkInteger;
    Description: 'Maximum output size of any tool in bytes, default 65536, hard limit 16 MB'; Runtime: False),
    (Name: 'previewlimit'; Aliases: ''; Kind: apkInteger;
    Description: 'Maximum tool preview length, 0 means unlimited'; Runtime: False),
    // Web options, saved
    (Name: 'web.searchurl'; Aliases: 'searchurl'; Kind: apkString;
    Description: 'URL template for web_search, use {query} placeholder'; Runtime: False),
    (Name: 'web.useragent'; Aliases: 'useragent'; Kind: apkString;
    Description: 'User-Agent header for web requests'; Runtime: False),
    (Name: 'web.timeout'; Aliases: 'web.requesttimeout'; Kind: apkInteger;
    Description: 'Timeout for web requests in ms'; Runtime: False),
    (Name: 'web.maxbytes'; Aliases: 'web.maxresponsebytes'; Kind: apkInteger;
    Description: 'Maximum response body size for web tools'; Runtime: False),
    (Name: 'web.striphtml'; Aliases: ''; Kind: apkBoolean;
    Description: 'Strip HTML tags from web responses'; Runtime: False),
    (Name: 'web.blocklocalhost'; Aliases: ''; Kind: apkBoolean;
    Description: 'Block localhost in web tools'; Runtime: False),
    (Name: 'web.blockprivateips'; Aliases: ''; Kind: apkBoolean;
    Description: 'Block private IPs in web tools'; Runtime: False),
    (Name: 'web.allowedhosts'; Aliases: 'allowedhosts'; Kind: apkHostList;
    Description: 'Comma separated host whitelist, empty or "none" allows any host'; Runtime: False),
    // Skills options, saved
    (Name: 'skills.searchurl'; Aliases: 'skills.search'; Kind: apkString;
    Description: 'URL template for skill search'; Runtime: False),
    (Name: 'skills.downloadurl'; Aliases: 'skills.download'; Kind: apkString;
    Description: 'URL template for skill download'; Runtime: False),
    (Name: 'skills.useragent'; Aliases: ''; Kind: apkString;
    Description: 'User-Agent header for skills requests'; Runtime: False),
    (Name: 'skills.timeout'; Aliases: 'skills.requesttimeout'; Kind: apkInteger;
    Description: 'Timeout for skills requests in ms'; Runtime: False),
    (Name: 'skills.maxbytes'; Aliases: 'skills.maxresponsebytes'; Kind: apkInteger;
    Description: 'Maximum HTTP response size for skills'; Runtime: False),
    (Name: 'skills.searchlimit'; Aliases: ''; Kind: apkInteger;
    Description: 'Maximum number of skill search results'; Runtime: False),
    (Name: 'skills.detailedsearch'; Aliases: ''; Kind: apkBoolean;
    Description: 'Fetch skill descriptions during search'; Runtime: False)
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
        else if Length(CurrentLine) + Length(WordText) + 1 <= AWidth then
          CurrentLine := CurrentLine + ' ' + WordText
        else
        begin
          ALines.Add(CurrentLine);
          CurrentLine := WordText;
        end;

        while Length(CurrentLine) > AWidth do
        begin
          ALines.Add(Copy(CurrentLine, 1, AWidth));
          Delete(CurrentLine, 1, AWidth);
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
      while Length(Prefix) < CONSOLE_NAME_WIDTH + 4 do
        Prefix := Prefix + ' ';
    end;
    Prefix := Prefix + ASeparator;

    ValueWidth := AWidth - Length(Prefix);
    if ValueWidth < 1 then
      ValueWidth := 1;

    WrapCell(AValue, ValueWidth, ALines);

    // Continuation lines align with the value
    for J := ALines.Count - 1 downto 1 do
      ALines[J] := StringOfChar(' ', Length(Prefix)) + ALines[J];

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
          while Length(LeftText) < LeftWidth do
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
  if (Length(AName) > CONSOLE_NAME_WIDTH) or (((Pos(#10, AValue) > 0) or (Pos(#13, AValue) > 0)) and
    (Length(AValue) > CONSOLE_FORMAT_WIDTH)) then
  begin
    Finish;
    ValueLines := TStringList.Create;
    try
      Prefix := '  `' + AName + '`';
      while Length(Prefix) < CONSOLE_NAME_WIDTH + 4 do
        Prefix := Prefix + ' ';
      Prefix := Prefix + ASeparator;

      if (Pos(#10, AValue) > 0) or (Pos(#13, AValue) > 0) then
        ValueLines.Text := AValue
      else
      begin
        ValueWidth := FWidth - Length(Prefix);
        if ValueWidth < 1 then
          ValueWidth := 1;
        WrapCell(AValue, ValueWidth, ValueLines);
      end;

      if ValueLines.Count > 0 then
        AddFullLine(Prefix + ValueLines[0])
      else
        AddFullLine(Prefix);

      // Align continuation lines with the first value character
      ValueWidth := Length(Prefix);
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
        AError := 'unknown tool: ' + Name;
        Exit;
      end
      else
        Include(AFeatures, F);
    end;
    if HasNone and HasAll then
    begin
      AError := 'cannot mix "none" and "all"';
      Exit;
    end;
    if HasNone and (AFeatures <> []) then
    begin
      AError := '"none" cannot be combined with other tools';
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
    Formatter.AddFullLine('# PlainConsole Help');

    Header('Commands');
    Row('cd [path]', 'change working directory');
    Row('pwd', 'show working directory');
    Row('new', 'create a new chat');
    Row('cls / clear', 'clear the current chat');
    Row('set <name> <value>', 'change a property');
    Row('get <name>', 'inspect a property');
    Row('config', 'show current settings');
    Row('models', 'list available models');
    Row('history', 'show command history');
    Row('systemprompt', 'show generated system prompt');
    Row('exit / quit', 'exit the console');

    Header('Agent');
    Row('help agent', 'agent settings and properties');
    Row('help modes', 'talk, task, plan and interview modes');
    Row('help planning', 'execution plan commands');
    Row('help tools', 'available tools and permissions');
    Row('help skills', 'Agent Skills management and usage');
    Row('help prompts', 'system, project and chat prompts');

    Header('Chats and projects');
    Row('help chats', 'chat management');
    Row('help projects', 'project management');

    Header('Terminal');
    Row('help terminal', 'shell and terminal settings');
    Row('help colors', 'terminal colors and roles');
    Row('help shortcuts', 'keyboard shortcuts');
    Row('ollama help', 'server and model management');

    Formatter.AddHeader('Type "help <section>" for section documentation.');
    Formatter.AddFullLine('# Type "help <command>" for detailed command and setting documentation.');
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
      Header('Ollama');
      Row('active', 'background refresh and connection');
      Row('baseurl', 'server URL, e.g. http://localhost:11434');
      Row('keepalive', 'keep loaded, -1 forever, 0 unload');
      Row('context', 'context window in tokens, 0 = Ollama default');
      Row('connectiontimeout', 'connect timeout ms');
      Row('requesttimeout', 'default request timeout ms');
      Row('pulltimeout', 'pull timeout ms, 0 = none');
      Row('modeltimeout', 'model load/unload timeout ms');

      Header('Agent');
      Row('model', 'model name, e.g. flint:40b');
      Row('systemprompt', 'message text or "from <file>"');
      Row('maxsteps', 'iterations per run, 0 = unlimited');
      Row('maxplanrequests', 'planning requests, 0 = unlimited');
      Row('streaming', 'stream content in real time');
      Row('think', 'default|on|off|low|medium|high');
      Row('tools', 'filetools,exec,git,interactive,finish,web,plan');
      Row('rootpath', 'sandbox directory for file tools');
      Row('keephistory', 'persist messages between runs');
      Row('log', 'log every step to stderr');
      Row('logtoolresult', 'log tool results');
      Row('loadagentsmd', 'load AGENTS.md instructions');
      Row('agentsfilename', 'instructions file name');
      Row('allowaccesstosystem', 'allow access outside RootPath');
      Row('blocksensitivefiles', 'block sensitive files');
      Row('execcommandtimeout', 'command timeout ms, 0 = unlimited');
      Row('maxtooloutputbytes', 'maximum tool output size, default 65536, max 16 MB');
      Row('previewlimit', 'maximum preview length, 0 = unlimited');

      Header('Web');
      Row('web.searchurl', 'template, {query} placeholder');
      Row('web.useragent', 'User-Agent header');
      Row('web.timeout', 'request timeout ms');
      Row('web.maxbytes', 'response body cap');
      Row('web.striphtml', 'strip HTML tags');
      Row('web.blocklocalhost', 'block localhost');
      Row('web.blockprivateips', 'block private IPv4');
      Row('web.allowedhosts', 'whitelist, "none" = any');

      Header('Values');
      Row('boolean', 'on off true false yes no 1 0');
      Row('list', 'comma separated, "none" clears');
      Row('text', 'single line, or "from <file>"');
      Row('runtime', 'context and active are not saved');

      Header('Examples');
      Formatter.AddFullLine('  *set baseurl http://192.168.1.10:11434*');
      Formatter.AddFullLine('  *set model qwen2.5:7b*');
      Formatter.AddFullLine('  *set maxtooloutputbytes 200000*');
    end
    else if S = 'modes' then
    begin
      Header('Agent modes');
      Row('talk', 'answer questions and discuss without autonomous execution');
      Row('task', 'execute tasks using available tools');
      Row('plan', 'create and follow a structured execution plan');
      Row('interview', 'collect requirements through questions, then execute the task');

      Header('Commands');
      Row('get mode', 'show the current agent mode');
      Row('set mode <mode>', 'change mode: talk, task, plan or interview');
      Row('Ctrl+Space', 'cycle through available modes');

      Header('Mode behavior');
      Row('talk', 'focuses on conversation and explanations');
      Row('task', 'can inspect files, execute commands and use tools');
      Row('plan', 'organizes work into steps and tracks progress');
      Row('interview', 'asks planned questions one by one before executing the task');
    end
    else if S = 'planning' then
    begin
      Header('Planning');
      Row('get plan', 'show the current execution plan');
      Row('set plan', 'clear the current execution plan');
      Row('set plan <text>', 'create or replace the execution plan');

      Header('Plan format');
      Row('one step per line', 'each line represents a plan step');
      Row('indented steps', 'use two spaces for substeps');
      Row('set plan <text>', 'send the complete plan as part of the command');

      Header('Related settings');
      Row('maxplanrequests', 'maximum model requests in planning mode');
      Row('tools', 'planning must be enabled in the tool feature set');
    end
    else if S = 'tools' then
    begin
      Header('Agent tools');
      Row('filetools', 'read, write and manage files');
      Row('exec', 'execute shell commands');
      Row('git', 'work with Git repositories');
      Row('interactive', 'ask the user for input');
      Row('finish', 'finish the current task');
      Row('web', 'search and retrieve web content');
      Row('skills', 'search, install and load Agent Skills');
      Row('plan', 'create and manage execution plans');

      Header('Tool configuration');
      Row('get tools', 'show enabled tools');
      Row('set tools <list>', 'enable selected tools');
      Row('set tools all', 'enable all available tools');
      Row('set tools none', 'disable all tools');

      Header('Examples');
      Formatter.AddFullLine('  *set tools filetools, exec*');
      Formatter.AddFullLine('  *set tools filetools, git, web*');
      Formatter.AddFullLine('  *get tools*');
    end
    else if S = 'skills' then
    begin
      Header('Agent Skills');

      Row('SkillsPath', 'directory containing installed skills');
      Row('SKILL.md', 'skill instructions and metadata');
      Row('references/', 'additional skill documentation');
      Row('scripts/', 'optional skill scripts, never executed automatically');

      Header('Commands');
      Row('skills', 'list installed skills');
      Row('new skill <name> [text or file]', 'create a skill from text or a file');
      Row('get skill [name]', 'list skills or display instructions');
      Row('set skill <name> from <file>', 'replace SKILL.md');
      Row('remove skill <name>', 'remove an installed skill');
      Row('skill search <query>', 'search configured web source');
      Row('skill fetch <id>', 'download and install a skill');

      Header('Agent tools');
      Row('skill_search', 'search configured web source');
      Row('skill_fetch', 'download and install a skill');
      Row('load_skill', 'load SKILL.md or an additional resource');

      Header('Behavior');
      Row('Behavior', 'Skills are loaded on demand.');
      Row('System prompt', 'Only names and descriptions are included.');
      Row('Loading', 'Full instructions are loaded through load_skill.');
      Row('Security', 'Skills cannot grant tool permissions.');
      Row('Scripts', 'Downloaded scripts are never executed automatically.');

      Header('Skills Options');
      Row('skills.searchurl', 'Search URL template, requires {query} and supports {limit}');
      Row('skills.downloadurl', 'Download URL template, requires {owner}, {repository}, {skill}');
      Row('skills.useragent', 'HTTP User-Agent');
      Row('skills.timeout', 'HTTP timeout in milliseconds');
      Row('skills.maxbytes', 'Maximum HTTP response size in bytes');
      Row('skills.searchlimit', 'Maximum search results, 1 to 100');
      Row('skills.detailedsearch', 'Fetch descriptions during search');
    end
    else if S = 'prompts' then
    begin
      Header('Prompts');
      Row('systemprompt', 'show the complete generated system prompt');
      Row('set systemprompt <text>', 'change the system prompt');
      Row('set systemprompt from <file>', 'load system prompt from a file');
      Row('set projectprompt <text>', 'set project-specific instructions');
      Row('get projectprompt', 'show project instructions');
      Row('set chatprompt <text>', 'set chat-specific instructions');
      Row('get chatprompt', 'show chat instructions');

      Header('Prompt composition');
      Row('System prompt', 'base instructions for the agent');
      Row('Project prompt', 'instructions for the current project');
      Row('Chat prompt', 'instructions for the current chat');

      Header('Examples');
      Formatter.AddFullLine('  *set systemprompt from prompt.txt*');
      Formatter.AddFullLine('  *systemprompt*');
      Formatter.AddFullLine('  *set chatprompt You are an expert Pascal developer*');
      Formatter.AddFullLine('  *set projectprompt Follow project coding conventions*');
    end
    else if S = 'chats' then
    begin
      Header('Chats');
      Row('new', 'create a new chat');
      Row('get chat', 'list all chats, * marks active');
      Row('set chat <name>', 'switch to a chat by name');
      Row('set chatname <name>', 'rename the active chat');
      Row('get chatname', 'show active chat name');
      Row('remove chat <name>', 'remove a chat');
      Row('cls / clear', 'clear the current chat');

      Header('Chat instructions');
      Row('set chatprompt <text>', 'set additional chat instructions');
      Row('get chatprompt', 'show additional chat instructions');

      Header('Examples');
      Formatter.AddFullLine('  *get chat*');
      Formatter.AddFullLine('  *set chat My project*');
      Formatter.AddFullLine('  *set chatname Main project*');
      Formatter.AddFullLine('  *get chatname*');

      Header('Keyboard shortcuts');
      Row('Ctrl+N', 'start a new chat');
      Row('Ctrl+Left/Right', 'switch between chats');
      Row('Ctrl+Shift+Del', 'delete the active chat');
      Row('Alt+Delete', 'clear the current chat');
      Row('Ctrl+Backspace', 'remove the last input and result');
      Row('Alt+PageUp/Down', 'navigate between user messages');
    end
    else if S = 'projects' then
    begin
      Header('Projects');
      Row('new project <name>', 'create a project and switch to it');
      Row('set project <name>', 'switch to an existing project');
      Row('get project', 'list all projects, * marks current');
      Row('set projectname <name>', 'rename the current project');
      Row('remove project <name>', 'remove a project and its chats');

      Header('Project instructions');
      Row('set projectprompt <text>', 'set additional project instructions');
      Row('get projectprompt', 'show additional project instructions');

      Header('Examples');
      Formatter.AddFullLine('  *new project PlainConsole*');
      Formatter.AddFullLine('  *set project TestProject*');
      Formatter.AddFullLine('  *set projectname PlainConsole*');
      Formatter.AddFullLine('  *set projectprompt Follow project coding conventions*');
      Formatter.AddFullLine('  *get projectprompt*');
    end
    else if (S = 'terminal') or (S = 'term') then
    begin
      Header('Terminal settings');
      Row('term.path', 'working directory');
      Row('term.shell', 'shell executable, can switch with # (PowerShell), @ (CMD), % (Bash)');
      Row('term.showthinking', 'on|off, show agent reasoning text');
      Row('term.keepscrollposition', 'on|off, preserve viewport while generating output');
      {$IFDEF WINDOWS}
      Row('term.cursor', 'default|blinkingblock|steadyblock|blinkingunderline|steadyunderline|blinkingbar|steadybar|thickunderline');
      {$ELSE}
      Row('term.cursor', 'default|blinkingblock|steadyblock|blinkingunderline|steadyunderline|blinkingbar|steadybar');
      {$ENDIF}
      Row('term.showagentstats', 'on|off, show final agent run statistics');
      Row('term.showtooloutput', 'on|off, show detailed tool arguments and results');
      Row('term.showtoolwrite', 'on|off, show file content changes made by write tools');
      Row('term.showtoolread', 'on|off, show content read by file tools');
      Row('term.previewreadlimit', 'maximum Read tool preview length, 0 = unlimited');
      Row('term.agentstatsformat', 'completion statistics template, supports placeholders');
      Row('term.toolcall', 'tool call template, supports placeholders');
      Row('term.thinkinglabel', 'plain text displayed before thinking');
      Row('term.prompt', 'command prompt template, supports placeholders');
      Row('term.commandtimeout', 'ms, user command timeout, 0 = none');

      Header('Terminal templates');
      Formatter.AddFullLine('  `term.agentstatsformat`');
      Formatter.AddFullLine('    {duration}, {ops}, {tool_count}, {tool_duration},');
      Formatter.AddFullLine('    {thinking_count}, {thinking_duration}, {answer_count}, {answer_duration},');
      Formatter.AddFullLine('    {prompt_tokens}, {eval_tokens}, {total_tokens}, {cached_tokens},');
      Formatter.AddFullLine('    {prompt_duration}, {eval_duration}, {model_duration}, {load_duration},');
      Formatter.AddFullLine('    {prompt_speed}, {eval_speed}');
      Formatter.AddFullLine('  `term.toolcall`');
      Formatter.AddFullLine('    {op}, {name}, {target}, {preview}, {args}, {result}');
      Formatter.AddFullLine('    Also supports JSON argument field placeholders');
      Formatter.AddFullLine('  `term.prompt`');
      Formatter.AddFullLine('    {info}, {model}, {default}, {path}, {shell},');
      Formatter.AddFullLine('    {context_used}, {context_total}, {context_percent}, {context},');
      Formatter.AddFullLine('    {context_used_kb}, {context_total_kb}, {context_kb},');
      Formatter.AddFullLine('    {mode}, {plan}, {project}, {chat}, {chatindex}');
      Formatter.AddFullLine('  `term.thinkinglabel`');
      Formatter.AddFullLine('    plain text, no placeholders');
      Formatter.AddFullLine('  `term.escdelay`');
      Formatter.AddFullLine('    ms, double Esc delay to cancel, 0 = immediate cancel');

      Header('Prefixes');
      Row('!', 'force execution in the currently selected shell');
      Row('@', 'force execution in CMD (Windows)');
      Row('#', 'force execution in PowerShell');
      Row('%', 'force execution in Bash');
      Row('?', 'force an agent query instead of shell execution');

      Header('Values');
      Row('boolean', 'on off true false yes no 1 0');
      Row('list', 'comma separated, "none" clears');
      Row('text', 'single line, or "from <file>"');

      Header('Examples');
      Formatter.AddFullLine('  *set term.prompt "[{info}][{mode} {plan}]{project}\{chat}({chatindex})\{path} {shell}> "*');
      Formatter.AddFullLine(
        '  *set term.agentstatsformat "[DONE] {duration} {eval_speed}tok/s | {ops} ops | Tools: {tool_count}/{tool_duration} | Thinking: {thinking_count}/{thinking_duration} | Answers: {answer_count}/{answer_duration}"*');
      Formatter.AddFullLine('  *set term.toolcall "{op}{name} {target}' + LineEnding + '{preview}' + LineEnding +
        '{args}' + LineEnding + '{result}"*');
      Formatter.AddFullLine('  *set term.thinkinglabel "[Thinking]"*');
      Formatter.AddFullLine('  *set term.cursor default*');

      Header('Keyboard shortcuts');
      Row('Enter', 'submit input');
      Row('Shift+Enter', 'insert a new line');
      Row('Ctrl+Enter', 'insert a new line');
      Row('Ctrl+Up/Down', 'navigate command history');
      Row('Ctrl+Shift+Up/Down', 'select first/last history entry');
      Row('Ctrl+Home/End', 'move to input start/end');
      Row('Shift+PageUp/Down', 'scroll output by one line');
      Row('PageUp/PageDown', 'scroll output by page');
      Row('Ctrl+Delete', 'delete the current terminal history entry');
      Row('Ctrl+A', 'select input or copy chat when empty');
      Row('Ctrl+C', 'copy selection or cancel current input');
      Row('Ctrl+X', 'cut selected text to clipboard');
      Row('Ctrl+V', 'paste from clipboard');
      Row('Shift+Left/Right', 'select text');
      Row('Left/Right', 'move cursor');
      Row('Up/Down', 'move vertically or navigate history');
      Row('Home/End', 'move to line start/end');
      Row('Escape', 'clear current input');
    end
    else if (S = 'colors') or (S = 'color') or (S = 'term.color') or (S = 'term.colors') then
    begin
      Header('Terminal colors');
      Row('term.color', '<role> [foreground|background] <color>');
      Row('get term.color', 'show the current color scheme');
      Row('defaulttext', 'regular terminal output');
      Row('thinkingtext', 'agent thinking text');
      Row('planbadge', 'execution plan status badge');
      Row('plantext', 'active and pending plan steps');
      Row('plancompleted', 'completed plan steps');
      Row('welcomebadge', 'welcome banner');
      Row('thinkingbadge', 'thinking label');
      Row('errorbadge', 'error messages');
      Row('warnbadge', 'warning messages');
      Row('agentdonebadge', 'successful agent completion statistics');
      Row('promptinput', 'user prompt and input');
      Row('log', 'agent log messages');
      Row('tooloutput.badge', 'tool call label');
      Row('tooloutput.readop', 'READ and EXEC operation labels');
      Row('tooloutput.writeop', 'WRITE operation labels');
      Row('tooloutput.key', 'JSON property names');
      Row('tooloutput.value', 'numeric and boolean values');
      Row('tooloutput.stringvalue', 'string values');
      Row('tooloutput.content', 'text content and code');
      Row('tooloutput.previewadded', 'added lines and their background');
      Row('tooloutput.previewremoved', 'removed lines and their background');
      Row('tooloutput.previewlinenumber', 'preview line numbers');
      Row('tooloutput.previewaddedmarker', 'added line markers');
      Row('tooloutput.previewremovedmarker', 'removed line markers');
      Row('tooloutput.previewtext', 'unchanged preview context lines');
      Row('markdown.marker', 'Markdown delimiters');
      Row('markdown.bold', 'bold text');
      Row('markdown.italic', 'italic text');
      Row('markdown.strikethrough', 'strikethrough text');
      Row('markdown.inlinecode', 'inline code');
      Row('markdown.fencedcode', 'fenced code block text');
      Row('markdown.highlight', 'highlighted text');
      Row('markdown.heading', 'heading text');
      Row('markdown.quote', 'blockquote text');
      Row('markdown.listmarker', 'list markers');
      Row('markdown.linktext', 'Markdown link text and square brackets');
      Row('markdown.linkurl', 'Markdown link URL and parentheses');

      Header('Colors');
      Row('', 'black red green yellow blue magenta cyan gray');
      Row('', 'darkgray lightred lightgreen lightyellow lightblue');
      Row('', 'lightmagenta lightcyan white');
      Row('', 'defaulttext and thinkingtext use a single color');
      Row('', 'other roles support foreground and background');

      Header('Examples');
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
      Header('Keyboard shortcuts');
      Header('Input');
      Row('Enter', 'submit input');
      Row('Shift+Enter / Ctrl+Enter', 'insert a new line');
      Row('Ctrl+A', 'select input or copy chat when empty');
      Row('Ctrl+C', 'copy selection or cancel current input');
      Row('Ctrl+X', 'cut selected text to clipboard');
      Row('Ctrl+V', 'paste from clipboard');
      Row('Ctrl+Backspace / Alt+Backspace', 'remove the last message and its displayed result');
      Row('Left/Right', 'move cursor');
      Row('Shift+Left/Right', 'select text');
      Row('Up/Down', 'move vertically or navigate history');
      Row('Home/End', 'move to the start or end of the current logical line');
      Row('Ctrl+Home/End', 'move the input cursor to the beginning or end of the input');
      Row('Escape', 'clear non-empty input');
      Header('Chats and modes');
      Row('Ctrl+N', 'start a new chat');
      Row('Ctrl+Left/Right', 'switch between chats');
      Row('Ctrl+Shift+Left/Right', 'move the active chat in the chat list');
      Row('Ctrl+Shift+Delete', 'delete the active chat after confirmation');
      Row('Ctrl+Space', 'cycle through available agent modes');
      Row('Alt+Delete', 'clear the current chat');
      Header('History');
      Row('Ctrl+Up/Down', 'navigate command history');
      Row('Ctrl+Shift+Up/Down', 'select the first or last history entry');
      Row('Ctrl+Delete', 'delete the currently selected terminal history entry');
      Header('Output navigation');
      Row('PageUp/PageDown', 'scroll output by one step');
      Row('Shift+PageUp/PageDown', 'scroll output by a larger step');
      Row('Alt+PageUp/PageDown', 'navigate between user messages');
      Header('Escape behavior');
      Row('Esc, Esc', 'exit when the prompt is empty; cancel ask_user when a question is active');
      Row('term.escdelay', 'sets the maximum delay between the two Escape presses');
      Row('ask_user', 'some shortcuts are ignored while user input is active');
    end
    else if S = 'prefixes' then
    begin
      Header('Command prefixes');
      Row('!', 'force execution in the selected shell');
      Row('?', 'force an agent query instead of shell execution');
      Row('@', 'force execution in CMD (Windows)');
      Row('#', 'force execution in PowerShell');
      Row('%', 'force execution in Bash');

      Header('Shell switching');
      Row('@ + Enter', 'switch to CMD (Windows)');
      Row('# + Enter', 'switch to PowerShell');
      Row('% + Enter', 'switch to Bash');
      Row('', 'Enter only the prefix to change the active shell.');
      Row('', 'The terminal confirms the selected executable.');
      Row('', 'Switching is available only for supported shells.');

      Header('Prompt symbol');
      Row('{shell}', 'shows the symbol of the active shell');
      Row('@', 'CMD');
      Row('#', 'PowerShell');
      Row('%', 'Bash');
      Row('!', 'unknown or unsupported shell');

      Header('Examples');
      Formatter.AddFullLine('  *# Get-Process*');
      Formatter.AddFullLine('  *@ dir*');
      Formatter.AddFullLine('  *% ls -la*');
      Formatter.AddFullLine('  *! dir*');
      Formatter.AddFullLine('  *? Explain how this command works*');
      Formatter.AddFullLine('  *Without a prefix, input is classified automatically.*');

      Header('Notes');
      Formatter.AddFullLine('  *Prefixes are stripped before command execution.*');
      Formatter.AddFullLine('  *CMD and PowerShell are available on Windows.*');
      Formatter.AddFullLine('  *Bash is available on Windows and Unix-like systems.*');
    end
    else
    begin
      Formatter.AddFullLine('Unknown help section: ' + ASection);
      Formatter.AddHeader('Available sections:');
      Formatter.AddFullLine('  agent, modes, planning, tools, prompts');
      Formatter.AddFullLine('  chats, projects, terminal, colors, shortcuts');
      Formatter.AddFullLine('  prefixes');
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
    Header('Description');
    Text('  ' + ADescription);
    Header('Usage');
    Text('  set ' + AProperty + ' <value>');
    Text('  get ' + AProperty);
    Header('Value');
    Row('Type', AType);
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
          'Working directory used by the terminal for external commands. ' +
          'The agent working directory is synchronized when appropriate.',
          'Directory path',
          'The directory must exist. An empty value is rejected.');
        Header('Examples');
        Example('set term.path C:\Projects');
        Example('get term.path');
      end
      else if Canonical = 'shell' then
      begin
        Header('TERM.SHELL');
        PropertyHelp('term.shell',
          'Executable used to run external terminal commands. This can be CMD, PowerShell, Bash or another compatible shell.',
          'Executable path or command name',
          'The value cannot be empty. Changing the shell does not execute a command.');
        Header('Examples');
        Example('set term.shell pwsh.exe');
        Example('set term.shell powershell.exe');
        Example('get term.shell');
      end
      else if Canonical = 'showthinking' then
      begin
        Header('TERM.SHOWTHINKING');
        PropertyHelp('term.showthinking',
          'Controls whether the model reasoning text is displayed in the terminal. ' +
          'When disabled, the ThinkingLabel is still displayed, but reasoning content is suppressed.',
          'Boolean',
          'Accepted values: on, off, true, false, yes, no, 1 and 0.');
        Header('Examples');
        Example('set term.showthinking on');
        Example('set term.showthinking off');
      end
      else if Canonical = 'keepscrollposition' then
      begin
        Header('TERM.KEEPSCROLLPOSITION');
        PropertyHelp('term.keepscrollposition',
          'Controls whether terminal output preserves the current viewport position while new output is generated.',
          'Boolean',
          'When enabled, output does not forcibly return the viewport to the bottom. When disabled, normal automatic scrolling is used.');
      end
      else if Canonical = 'showagentstats' then
      begin
        Header('TERM.SHOWAGENTSTATS');
        PropertyHelp('term.showagentstats',
          'Controls the display of the final statistics line after an agent run.',
          'Boolean',
          'Disabling this option hides the statistics line. It does not disable collection of agent statistics.');
      end
      else if Canonical = 'showtooloutput' then
      begin
        Header('TERM.SHOWTOOLOUTPUT');
        PropertyHelp('term.showtooloutput',
          'Controls the display of detailed tool arguments and tool results.',
          'Boolean',
          'This setting is independent of the read and write preview settings. Tool errors can have separate visibility rules.');
      end
      else if Canonical = 'showtoolread' then
      begin
        Header('TERM.SHOWTOOLREAD');
        PropertyHelp('term.showtoolread',
          'Controls previews of content read by file and related tools.',
          'Boolean',
          'The PreviewReadLimit setting controls the maximum preview length. Tool errors are handled separately from ordinary previews.');
      end
      else if Canonical = 'showtoolwrite' then
      begin
        Header('TERM.SHOWTOOLWRITE');
        PropertyHelp('term.showtoolwrite',
          'Controls previews of changes made by file-writing and file-management tools.',
          'Boolean',
          'This includes file modifications, creation, deletion, copying, moving and patch operations. Tool errors are handled separately.');
      end
      else if Canonical = 'previewreadlimit' then
      begin
        Header('TERM.PREVIEWREADLIMIT');
        PropertyHelp('term.previewreadlimit',
          'Maximum length of content displayed in read-tool previews.',
          'Non-negative integer',
          'Zero means unlimited. Positive values below 5 are rejected.');
        Header('Examples');
        Example('set term.previewreadlimit 320');
        Example('set term.previewreadlimit 0');
      end
      else if Canonical = 'agentstatsformat' then
      begin
        Header('TERM.AGENTSTATSFORMAT');
        Text('  Defines the template used for the final agent completion statistics line.');
        Text('  Placeholders are replaced with statistics collected during the current run.');
        Header('Usage');
        Text('  set term.agentstatsformat <format>');
        Text('  get term.agentstatsformat');
        Header('General statistics');
        Row('{duration}', 'Total elapsed time of the agent run.');
        Row('{ops}', 'Total number of operations: tools, thinking blocks and answer blocks.');
        Row('{tool_count}', 'Number of tool calls.');
        Row('{tool_duration}', 'Total time spent executing tools.');
        Row('{thinking_count}', 'Number of thinking blocks.');
        Row('{thinking_duration}', 'Total time spent generating thinking content.');
        Row('{answer_count}', 'Number of answer blocks.');
        Row('{answer_duration}', 'Total time spent generating answer content.');
        Header('Token statistics');
        Row('{prompt_tokens}', 'Number of prompt tokens evaluated by Ollama.');
        Row('{eval_tokens}', 'Number of generated tokens.');
        Row('{total_tokens}', 'Sum of prompt and generated tokens.');
        Row('{cached_tokens}', 'Number of cached prompt tokens reported by Ollama.');
        Header('Timing statistics');
        Row('{prompt_duration}', 'Time spent evaluating the prompt.');
        Row('{eval_duration}', 'Time spent generating tokens.');
        Row('{model_duration}', 'Total model execution time.');
        Row('{load_duration}', 'Time spent loading the model.');
        Header('Performance');
        Row('{prompt_speed}', 'Prompt evaluation speed in tokens per second.');
        Row('{eval_speed}', 'Generation speed in tokens per second.');
        Header('Formatting details');
        Text('  Duration values use the terminal elapsed-time formatter.');
        Text('  Speed values are formatted with one decimal place.');
        Text('  Token counts are integer values.');
        Text('  If a statistic is unavailable, its numeric value can be zero.');
        Text('  Unknown placeholders are not expanded and remain in the output.');
        Header('Examples');
        Example('set term.agentstatsformat "[DONE] {duration} | {eval_speed} tok/s"');
        Example('set term.agentstatsformat "{total_tokens} tokens | {prompt_tokens} prompt | {eval_tokens} generated"');
        Example('set term.agentstatsformat "Tools: {tool_count} ({tool_duration}) | Thinking: {thinking_duration}"');
        Example('set term.agentstatsformat "Prompt: {prompt_speed} tok/s | Generation: {eval_speed} tok/s"');
      end
      else if Canonical = 'toolcall' then
      begin
        Header('TERM.TOOLCALL');
        Text('  Defines the layout used to display an agent tool call.');
        Text('  The template is processed line by line.');
        Header('Usage');
        Text('  set term.toolcall <format>');
        Text('  get term.toolcall');
        Header('Standard placeholders');
        Row('{op}', 'Operation category or marker.');
        Row('{name}', 'Tool name formatted for display.');
        Row('{target}', 'Primary target extracted from tool arguments.');
        Row('{preview}', 'Formatted tool preview, displayed when ShowToolRead or ShowToolWrite allows it.');
        Row('{args}', 'Detailed JSON arguments, displayed when ShowToolOutput is enabled.');
        Row('{result}', 'Marks the position where the tool result is displayed.');
        Header('JSON argument placeholders');
        Text('  JSON argument fields can also be referenced by their field names.');
        Text('  The actual available fields depend on the tool being executed.');
        Text('  Use the argument field names supplied by the tool schema.');
        Header('Special behavior');
        Text('  A line containing only {args} is handled as a dedicated argument block.');
        Text('  The arguments block is hidden when term.showtooloutput is disabled.');
        Text('  A line containing {result} is a result insertion point, not ordinary text.');
        Text('  The result is displayed after the tool execution completes.');
        Text('  The finish tool has its own display and does not use the normal template.');
        Header('Examples');
        Example('set term.toolcall "{op}{name} {target}' + LineEnding + '{preview}"');
        Example('set term.toolcall "{op}{name} {target}' + LineEnding + '{args}' + LineEnding + '{result}"');
      end
      else if Canonical = 'thinkinglabel' then
      begin
        Header('TERM.THINKINGLABEL');
        PropertyHelp('term.thinkinglabel',
          'Plain text printed before the model thinking section.',
          'Non-empty text',
          'This property does not expand placeholders. It cannot be empty.');
        Header('Examples');
        Example('set term.thinkinglabel "[Thinking]"');
      end
      else if Canonical = 'prompt' then
      begin
        Header('TERM.PROMPT');
        Text('  Defines the command prompt displayed before terminal input.');
        Text('  Path delimiters in the template are normalized to the current operating system.');
        Header('Usage');
        Text('  set term.prompt <format>');
        Text('  get term.prompt');
        Header('Placeholders');
        Row('{info}', 'Combined model label and context usage when available.');
        Row('{model}', 'Current model name.');
        Row('{default}', 'Default model label when no model is selected.');
        Row('{path}', 'Current working directory.');
        Row('{shell}', 'Symbol identifying the active shell.');
        Row('{mode}', 'Current agent mode.');
        Row('{plan}', 'Compact current plan status or position.');
        Row('{project}', 'Current project name.');
        Row('{chat}', 'Current chat name.');
        Row('{chatindex}', 'Current chat position.');
        Row('{context_used}', 'Used context tokens.');
        Row('{context_total}', 'Total context tokens.');
        Row('{context_percent}', 'Context usage percentage.');
        Row('{context}', 'Combined used/total context value.');
        Row('{context_used_kb}', 'Used context in thousands of tokens.');
        Row('{context_total_kb}', 'Total context in thousands of tokens.');
        Row('{context_kb}', 'Combined context value in thousands of tokens.');
        Header('Examples');
        Example('set term.prompt "[{info}] {project}\{chat} {path} {shell}> "');
        Example('set term.prompt "[{mode}] [{context_percent}%] {path}> "');
      end
      else if Canonical = 'commandtimeout' then
      begin
        Header('TERM.COMMANDTIMEOUT');
        PropertyHelp('term.commandtimeout',
          'Maximum execution time for commands entered directly into the terminal.',
          'Non-negative integer, milliseconds',
          'Zero disables the timeout. This setting applies to user-entered shell commands.');
      end
      else if Canonical = 'escdelay' then
      begin
        Header('TERM.ESCDELAY');
        PropertyHelp('term.escdelay',
          'Time window in milliseconds for the second Escape press.',
          'Non-negative integer, milliseconds',
          'On Windows, this controls double-Esc exit and ask_user cancellation. Zero disables the confirmation window.');
        Header('Keyboard behavior');
        Text('  With an empty prompt, press Esc twice within this delay to exit.');
        Text('  During ask_user, press Esc twice within this delay to cancel the question.');
        Text('  If the prompt contains text, the first Esc clears the input instead.');
        Text('  Keyboard handling is available in the Windows interactive console.');
      end
      else if Canonical = 'cursor' then
      begin
        Header('TERM.CURSOR');
        PropertyHelp('term.cursor',
          'Controls the terminal cursor appearance.',
          'Cursor style',
          'Supported values: default, blinkingblock, steadyblock, blinkingunderline, steadyunderline, blinkingbar and steadybar. ' +
          'Thickunderline is additionally supported on Windows only.');
      end
      else if Canonical = 'color' then
      begin
        Header('TERM.COLOR');
        Text('  Changes the terminal color scheme.');
        Header('Usage');
        Text('  set term.color <role> <color>');
        Text('  set term.color <role> foreground <color>');
        Text('  set term.color <role> background <color>');
        Text('  get term.color');
        Text('  get term.color <role>');
        Header('Color names');
        Text('  black, red, green, yellow, blue, magenta, cyan, gray, darkgray,');
        Text('  lightred, lightgreen, lightyellow, lightblue, lightmagenta, lightcyan, white');
        Header('Color roles');
        Text('  Use help colors for the complete list of supported color roles.');
        Header('Notes');
        Text('  Markdown roles accept a single foreground color.');
        Text('  Some ToolOutput roles also accept a foreground/background pair.');
        Text('  Not every role supports both foreground and background.');
        Header('Examples');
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
        Text('  Displays or changes the context window override used by Ollama.');
        Header('Usage');
        Text('  ollama context');
        Text('  ollama context <tokens>');
        Header('Arguments');
        Row('<tokens>', 'Non-negative integer specifying the context window size in tokens.');
        Header('Behavior');
        Text('  Without an argument, displays the current num_ctx value.');
        Text('  A value of zero restores the Ollama model default.');
        Text('  A positive value sets OllamaManager.NumCtx and updates the agent context total.');
        Text('  Negative values and invalid integers are rejected.');
        Header('Examples');
        Example('ollama context');
        Example('ollama context 8192');
        Example('ollama context 32768');
        Example('ollama context 0');
      end
      else if Canonical = 'list' then
      begin
        Header('OLLAMA LIST');
        Text('  Refreshes the model list from the configured Ollama server.');
        Text('  Displays installed models after the refresh completes.');
        Header('Usage');
        Text('  ollama list');
        Text('  ollama ls');
        Text('  models');
      end
      else if Canonical = 'ps' then
      begin
        Header('OLLAMA PS');
        Text('  Displays models currently loaded in memory.');
        Header('Usage');
        Text('  ollama ps');
      end
      else if Canonical = 'show' then
      begin
        Header('OLLAMA SHOW');
        Text('  Retrieves model information from the Ollama API and displays the response as JSON.');
        Header('Usage');
        Text('  ollama show <model>');
      end
      else if Canonical = 'pull' then
      begin
        Header('OLLAMA PULL');
        Text('  Downloads a model from the configured Ollama registry.');
        Header('Usage');
        Text('  ollama pull <model>');
        Text('  Progress is displayed while the server reports download activity.');
        Text('  Escape can request cancellation of the active download.');
      end
      else if Canonical = 'rm' then
      begin
        Header('OLLAMA RM');
        Text('  Deletes an installed model from the Ollama server.');
        Header('Usage');
        Text('  ollama rm <model>');
        Text('  Alias: ollama delete <model>');
      end
      else if Canonical = 'copy' then
      begin
        Header('OLLAMA COPY');
        Text('  Copies an existing model under another name.');
        Header('Usage');
        Text('  ollama copy <source> <destination>');
      end
      else if Canonical = 'create' then
      begin
        Header('OLLAMA CREATE');
        Text('  Creates a model using a Modelfile on disk.');
        Header('Usage');
        Text('  ollama create <name> <modelfile-path>');
      end
      else if Canonical = 'load' then
      begin
        Header('OLLAMA LOAD');
        Text('  Loads a model into memory using the Ollama API.');
        Header('Usage');
        Text('  ollama load <model>');
      end
      else if (Canonical = 'unload') or (Canonical = 'stop') then
      begin
        Header('OLLAMA UNLOAD');
        Text('  Unloads a model from memory. The stop command is an alias.');
        Header('Usage');
        Text('  ollama unload <model>');
        Text('  ollama stop <model>');
      end
      else if Canonical = 'test' then
      begin
        Header('OLLAMA TEST');
        Text('  Runs a benchmark generation request against the selected model.');
        Header('Usage');
        Text('  ollama test <model>');
        Header('Benchmark');
        Row('Prompt', 'Fixed benchmark prompt.');
        Row('Generation', 'Up to 512 generated tokens.');
        Row('Results', 'Load time, prompt evaluation, generation time and token rates.');
      end
      else if Canonical = 'version' then
      begin
        Header('OLLAMA VERSION');
        Text('  Retrieves and displays the server version.');
        Header('Usage');
        Text('  ollama version');
        Text('  Aliases: ollama --version, ollama -v');
      end
      else
        Found := False;
    end
    // Built-in terminal commands
    else if Name = 'exit' then
    begin
      Header('EXIT / QUIT');
      Text('  Terminates the terminal session.');
      Header('Usage');
      Text('  exit');
      Text('  quit');
      Header('Keyboard shortcuts');
      Text('  On Windows, press Esc twice with an empty prompt.');
      Text('  Both presses must occur within term.escdelay.');
      Text('  If the prompt contains text, the first Esc clears it.');
      Text('  During ask_user, double-Esc cancels the current question instead.');
    end
    else if Name = 'cd' then
    begin
      Header('CD');
      Text('  Changes the terminal working directory.');
      Header('Usage');
      Text('  cd [path]');
      Text('  cd /d <path>  (CMD-compatible drive switching)');
      Text('  cd <drive>:   (Windows)');
      Header('Behavior');
      Text('  Without a path, displays the current working directory.');
      Text('  Relative paths are resolved against the current terminal directory.');
      Text('  Absolute paths are used directly.');
      Text('  The target directory must exist.');
      Header('Examples');
      Example('cd ..');
      Example('cd C:\Projects');
      Example('cd');
    end
    else if Name = 'pwd' then
    begin
      Header('PWD');
      Text('  Displays the current terminal working directory.');
      Header('Usage');
      Text('  pwd');
    end
    else if Name = 'cls' then
    begin
      Header('CLS / CLEAR');
      Text('  Clears the terminal screen and the current chat history.');
      Header('Usage');
      Text('  cls');
      Text('  clear');
      Header('Behavior');
      Text('  Clears agent conversation history and usage counters.');
      Text('  Clears terminal chat buffers and shell output buffers.');
      Text('  Does not create a new chat.');
      Text('  Windows shortcut: Alt+Delete.');
    end
    else if Name = 'new' then
    begin
      Header('NEW');
      Text('  Creates a new chat and switches to it.');
      Header('Usage');
      Text('  new');
      Text('  new project <name>');
      Text('  new skill <name>');
      Text('  new skill <name> from <text>');
      Header('Behavior');
      Text('  A new chat inherits the mode selected by the agent implementation.');
      Text('  The project form creates a project through the host project event.');
      Text('  Windows shortcut: Ctrl+N creates a new chat.');
    end
    else if Name = 'remove' then
    begin
      Header('REMOVE');
      Text('  Removes a chat or project.');
      Header('Usage');
      Text('  remove chat <name>');
      Text('  remove project <name>');
      Text('  remove skill <name>');
      Header('Behavior');
      Text('  Chat names may be enclosed in double quotes.');
      Text('  Removing a chat restores the active chat.');
      Text('  Project removal is delegated to the host project handler.');
      Text('  Windows shortcut: Ctrl+Shift+Delete deletes the active chat after confirmation.');
    end
    else if Name = 'history' then
    begin
      Header('HISTORY');
      Text('  Displays commands stored in the terminal input history.');
      Header('Usage');
      Text('  history');
      Text('  This is terminal command history, not the agent conversation history.');
      Text('  Windows shortcuts: Ctrl+Up/Down navigate history; Ctrl+Delete removes the selected entry.');
      Text('  Ctrl+Shift+Up/Down jump to the first or last history entry.');
    end
    else if Name = 'help' then
    begin
      Header('HELP');
      Text('  Displays the main help, a help section or detailed command documentation.');
      Header('Usage');
      Text('  help');
      Text('  help <section>');
      Text('  help <command>');
      Text('  help shortcuts');
      Text('  help term.agentstatsformat');
      Text('  help ollama.context');
      Header('Behavior');
      Text('  Section names are handled by FormatHelpSection.');
      Text('  Detailed command names are handled by FormatDetailedHelp.');
      Text('  Command names are case-insensitive.');
      Text('  Aliases: h and ?.');
    end
    else if Name = 'set' then
    begin
      Header('SET');
      Text('  Changes an agent, terminal or session property.');
      Header('Usage');
      Text('  set <name> <value>');
      Text('  set systemprompt from <file>');
      Text('  set skill <name> from <file>');
      Header('Behavior');
      Text('  term.* properties are handled by SetTermProperty.');
      Text('  Other supported properties are handled by SetAgentProperty.');
      Text('  mode, plan, chat, chatname, chatprompt and project settings have dedicated handlers.');
      Text('  Values are parsed according to the property type.');
      Text('  Windows shortcut: Ctrl+Space cycles through the available agent modes.');
      Header('Value formats');
      Row('Boolean', 'on, off, true, false, yes, no, 1, 0.');
      Row('Integer', 'Decimal integer, subject to property-specific limits.');
      Row('List', 'Comma-separated values; none clears a list where supported.');
      Row('Text', 'Text value; some prompt properties support from <file>.');
      Header('Examples');
      Example('set streaming on');
      Example('set tools filetools, git, web');
      Example('set term.showthinking off');
      Example('set mode interview');
      Example('set systemprompt from prompt.txt');
    end
    else if Name = 'get' then
    begin
      Header('GET');
      Text('  Reads the current value of a property or session setting.');
      Header('Usage');
      Text('  get <name>');
      Text('  get skill');
      Text('  get skill <name>');
      Header('Supported special names');
      Row('mode', 'Current agent mode.');
      Row('plan', 'Current execution plan.');
      Row('chat', 'List of chats; an asterisk marks the active chat.');
      Row('chatname', 'Name of the active chat.');
      Row('chatprompt', 'Additional instructions for the active chat.');
      Row('project', 'Project list and current project.');
      Row('projectprompt', 'Additional project instructions.');
      Row('term.*', 'Terminal properties.');
      Row('other names', 'Agent and Ollama properties.');
      Header('Examples');
      Example('get model');
      Example('get term.prompt');
      Example('get mode');
      Example('get plan');
    end
    else if Name = 'config' then
    begin
      Header('CONFIG');
      Text('  Displays the current agent, Ollama and terminal configuration.');
      Header('Usage');
      Text('  config');
      Text('  config colors');
      Text('  settings');
      Header('Behavior');
      Text('  The colors argument displays the terminal color configuration.');
      Text('  Configuration output is formatted as a Markdown document.');
    end
    else if Name = 'systemprompt' then
    begin
      Header('SYSTEMPROMPT');
      Text('  Displays the generated system prompt currently assembled by the agent.');
      Header('Usage');
      Text('  systemprompt');
      Header('Behavior');
      Text('  Includes the effective agent instructions and currently available tool schema.');
      Text('  Tool availability depends on the active mode and model capabilities.');
      Text('  This command displays the generated prompt; it does not modify it.');
    end
    else if Name = 'skill' then
    begin
      Header('SKILL');

      Text('  Manages installed Agent Skills and accesses configured web source.');
      Header('Usage');
      Text('  skills');
      Text('  skill list');
      Text('  skill search <query>');
      Text('  skill fetch <owner/repository/skill>');
      Text('  skill show <name>');
      Text('  skill new <name>');
      Text('  skill new <name> from <text>');
      Text('  skill remove <name>');
      Text('  skill set <name> from <file>');

      Header('Behavior');
      Text('  Skills are stored in the application settings directory under skills/.');
      Text('  Search returns skill IDs that can be passed to fetch.');
      Text('  Fetch does not overwrite an existing skill.');
      Text('  Set replaces the complete SKILL.md file.');
      Text('  Remove deletes the selected skill directory.');
    end
    else if Name = 'models' then
    begin
      Header('MODELS');
      Text('  Refreshes the installed model list from the configured Ollama server.');
      Header('Usage');
      Text('  models');
      Header('Behavior');
      Text('  Always requests a fresh model list.');
      Text('  Requires an attached agent and OllamaManager.');
    end
    else if Name = 'ollama' then
    begin
      Header('OLLAMA');
      Text('  Manages models through the Ollama HTTP API.');
      Text('  The command does not invoke the external Ollama CLI.');
      Header('Usage');
      Text('  ollama <subcommand>');
      Header('Subcommands');
      Row('list / ls', 'List installed models.');
      Row('ps', 'List running models.');
      Row('show', 'Show model information.');
      Row('pull', 'Download a model.');
      Row('rm / delete', 'Delete a model.');
      Row('copy', 'Copy a model.');
      Row('create', 'Create a model from a Modelfile.');
      Row('load / unload / stop', 'Load or unload a model.');
      Row('test', 'Run a benchmark.');
      Row('context', 'Inspect or change context size.');
      Row('version', 'Show server version.');
      Row('help', 'Show Ollama command help.');
      Text('  Use help ollama.context for detailed context configuration help.');
    end
    else if Name = 'version' then
    begin
      Header('VERSION');
      Text('  Invokes the host version-check event when assigned.');
      Header('Usage');
      Text('  version');
      Text('  If no event is assigned, displays the application name.');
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
            Description := PROPERTIES[I].Description;
            Aliases := PROPERTIES[I].Aliases;
            case PROPERTIES[I].Kind of
              apkString: ValueType := 'String';
              apkInteger: ValueType := 'Integer';
              apkBoolean: ValueType := 'Boolean';
              apkFeatureSet: ValueType := 'Comma-separated feature list';
              apkText: ValueType := 'Text';
              apkHostList: ValueType := 'Comma-separated host list';
              apkThinkMode: ValueType := 'Thinking mode';
              else
                ;
            end;

            Header(UpperCase(Canonical));
            PropertyHelp(Canonical, Description, ValueType, string.Empty);

            if Aliases <> string.Empty then
              Row('Aliases', StringReplace(Aliases, ',', ', ', [rfReplaceAll]));

            if PROPERTIES[I].Runtime then
              Text('  Runtime-only setting: this value is not stored in the settings file.')
            else
              Text('  Persistent setting: this value is part of the agent configuration.');

            if Canonical = 'tools' then
            begin
              Header('Available features');
              Row('filetools', 'File reading, writing and management.');
              Row('exec', 'Shell command execution.');
              Row('git', 'Git repository operations.');
              Row('interactive', 'Ask the user questions.');
              Row('finish', 'Explicitly finish an agent task.');
              Row('web', 'Web search and retrieval.');
              Row('plan', 'Execution planning tools.');
              Row('skills', 'Agent Skills search, installation and loading.');
              Text('  all enables every feature; none disables all features.');
            end
            else if Canonical = 'think' then
            begin
              Header('Accepted values');
              Row('default', 'Use the model/server default.');
              Row('on', 'Enable model thinking.');
              Row('off', 'Disable model thinking.');
              Row('low / medium / high', 'Request the corresponding thinking level.');
            end
            else if Canonical = 'systemprompt' then
            begin
              Header('File input');
              Text('  Use set systemprompt from <file> to load multiline text.');
              Text('  The file is read as UTF-8 text.');
            end
            else if Canonical = 'numctx' then
            begin
              Header('Behavior');
              Text('  Zero means use the model context default.');
              Text('  This is a runtime OllamaManager setting.');
              Text('  Use ollama context for the dedicated command interface.');
            end
            else if Canonical = 'keepalive' then
            begin
              Header('Values');
              Row('-1', 'Keep the model loaded indefinitely.');
              Row('0', 'Unload the model after the request.');
              Row('positive', 'Keep the model loaded for the specified duration.');
            end
            else if Canonical = 'maxsteps' then
            begin
              Header('Behavior');
              Text('  Limits agent execution iterations in a run.');
              Text('  Zero means unlimited iterations.');
            end
            else if Canonical = 'maxplanrequests' then
            begin
              Header('Behavior');
              Text('  Limits model requests used during planning.');
              Text('  Zero means unlimited planning requests.');
            end
            else if Canonical = 'blocksensitivefiles' then
            begin
              Header('Security');
              Text('  Enables sensitive-file access restrictions in file tools.');
              Text('  This is separate from AllowAccessToSystem, which controls access outside RootPath.');
            end
            else if Canonical = 'allowaccesstosystem' then
            begin
              Header('Security');
              Text('  Controls whether file tools may access paths outside RootPath.');
              Text('  This does not disable sensitive-file protection.');
            end
            else if Canonical = 'web.searchurl' then
            begin
              Header('Template');
              Row('{query}', 'Search query inserted into the URL template.');
            end
            else if Canonical = 'web.allowedhosts' then
            begin
              Header('Behavior');
              Text('  A comma-separated list of permitted hosts.');
              Text('  Empty or none allows any host, subject to the other web security checks.');
            end;

            Header('Examples');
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
    Formatter.AddFullLine('Ollama server management via the API, no external CLI');

    Header('List');
    Row('ollama list', 'installed models');
    Row('ollama ps', 'running models');
    Row('ollama show <model>', 'details as JSON');
    Row('ollama version', 'server version');

    Header('Models');
    Row('ollama pull <model>', 'download from registry');
    Row('ollama rm <model>', 'delete installed model');
    Row('ollama copy <src> <dst>', 'copy under a new name');
    Row('ollama create <name> <file>', 'build from a Modelfile');

    Header('Memory');
    Row('ollama load <model>', 'load into memory');
    Row('ollama unload <model>', 'unload from memory');
    Row('ollama stop <model>', 'same as unload');
    Row('ollama test <model>', 'run a model performance benchmark');
    Header('Other');
    Row('ollama context', 'show current context window');
    Row('ollama context <tokens>', 'set context window, 0 = default');
    Row('ollama help', 'this help');

    Header('Context examples');
    Row('ollama context', 'show current context window');
    Row('ollama context 8192', 'set 8K tokens');
    Row('ollama context 32768', 'set 32K tokens');
    Row('ollama context 262144', 'set 256K tokens');
    Row('ollama context 0', 'use Ollama default');
    Row('', 'Values are specified in tokens, not thousands');

    Formatter.AddBlankLine;
    Formatter.AddFullLine('  Uses baseurl, never invokes the shell');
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
    Result := 'foreground ' + TermColorName(APair.Foreground) + ', background ' + TermColorName(APair.Background);
  end;

begin
  Formatter := TConsoleTextFormatter.Create;
  try
    if AColors then
    begin
      if Assigned(ATermManager) then
      begin
        Formatter.AddHeader('Terminal colors');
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
      Formatter.AddHeader('Ollama Settings');

      if not Assigned(AAgent) then
        Formatter.AddFullLine('  (no agent attached)')
      else
      begin
        // OllamaManager settings
        if Assigned(AAgent.OllamaManager) then
        begin
          Row('active', BoolToStrValue(AAgent.OllamaManager.Active));
          if AAgent.OllamaManager.BaseURL = string.Empty then
            Row('baseurl', '(empty)')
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
          Row('baseurl', '(no OllamaManager)');
          Formatter.AddBlankLine;
        end;

        // Agent block
        Formatter.AddHeader('Agent Settings');

        Row('model', AAgent.ModelName);
        if string(AAgent.SystemPrompt) = string.Empty then
          Row('systemprompt', '(empty)')
        else
          Row('systemprompt', AAgent.SystemPrompt.Preview(AAgent.PreviewLimit));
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
        Row('maxtooloutputbytes', IntToStr(AAgent.MaxToolOutputBytes) + ' bytes (max 16 MB)');
        Row('previewlimit', IntToStr(AAgent.PreviewLimit));

        Formatter.AddBlankLine;
        Formatter.AddHeader('Current Environment');
        Row('project', AAgent.ProjectName);

        if Trim(AAgent.ProjectPrompt) = string.Empty then
          Row('projectprompt', '(empty)')
        else
          Row('projectprompt', AAgent.ProjectPrompt.Preview(AAgent.PreviewLimit));

        if Assigned(AAgent.ActiveChat) then
        begin
          Row('chat', AAgent.ActiveChat.Name);

          if Trim(AAgent.ActiveChat.ChatPrompt) = string.Empty then
            Row('chatprompt', '(empty)')
          else
            Row('chatprompt', AAgent.ActiveChat.ChatPrompt.Preview(AAgent.PreviewLimit));
        end
        else
        begin
          Row('chat', '(none)');
          Row('chatprompt', '(empty)');
        end;

        Formatter.AddBlankLine;
        Formatter.AddHeader('Web Options');
        Row('web.searchurl', AAgent.WebOptions.SearchUrl.Preview(AAgent.PreviewLimit));
        Row('web.useragent', AAgent.WebOptions.UserAgent.Preview(AAgent.PreviewLimit));
        Row('web.timeout', IntToStr(AAgent.WebOptions.RequestTimeout));
        Row('web.maxbytes', IntToStr(AAgent.WebOptions.MaxResponseBytes));
        Row('web.striphtml', BoolToStrValue(AAgent.WebOptions.StripHtml));
        Row('web.blocklocalhost', BoolToStrValue(AAgent.WebOptions.BlockLocalhost));
        Row('web.blockprivateips', BoolToStrValue(AAgent.WebOptions.BlockPrivateIPs));
        if AAgent.WebOptions.AllowedHosts.Count = 0 then
          Row('web.allowedhosts', '(any host)')
        else if AAgent.WebOptions.AllowedHosts.Count > 5 then
          Row('web.allowedhosts', IntToStr(AAgent.WebOptions.AllowedHosts.Count) + ' hosts, use "get web.allowedhosts" to list')
        else
          Row('web.allowedhosts', StringReplace(AAgent.WebOptions.AllowedHosts.CommaText, ',', ', ', [rfReplaceAll]));

        Formatter.AddBlankLine;
        Formatter.AddHeader('Skills Options');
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
        Formatter.AddHeader('Terminal');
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
          Row('term.commandtimeout', '0 (unlimited)')
        else
          Row('term.commandtimeout', IntToStr(ATermManager.CommandTimeout));

        Row('term.escdelay', IntToStr(ATermManager.EscDelay));
        Formatter.AddBlankLine;
        Formatter.AddFullLine('# Enter "config colors" to view terminal colors');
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
    AError := 'no agent attached';
    Exit;
  end;
  if not Assigned(AAgent.OllamaManager) then
  begin
    AError := 'agent has no OllamaManager';
    Exit;
  end;
  if not AAgent.OllamaManager.Active then
  begin
    AError := 'OllamaManager is inactive, enable with "set active on"';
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
      AError := 'timeout waiting for models list from ' + AAgent.OllamaManager.BaseURL;
      Exit;
    end;
    if not Collector.Success then
    begin
      if Collector.ErrorMsg = '' then
        AError := 'failed to fetch models'
      else
        AError := Collector.ErrorMsg;
      Exit;
    end;

    T := TStringList.Create;
    try
      T.Add('Available models (' + IntToStr(Collector.Models.Count) + ') at ' + AAgent.OllamaManager.BaseURL + ':');
      if Collector.Models.Count = 0 then
        T.Add('  (no models installed)')
      else
        for I := 0 to Collector.Models.Count - 1 do
        begin
          if Collector.Models[I] = AAgent.ModelName then
            T.Add('  * ' + Collector.Models[I])
          else
            T.Add('    ' + Collector.Models[I]);
        end;
      T.Add('');
      T.Add('Use "set model <name>" to switch, * marks current selection');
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
    AError := 'no agent attached';
    Exit;
  end;
  if not FindProperty(AName, Canonical) then
  begin
    AError := 'unknown property: ' + AName + ', use "help" for list';
    Exit;
  end;
  // Manager-owned properties
  if (Canonical = 'baseurl') or (Canonical = 'keepalive') or (Canonical = 'connectiontimeout') or
    (Canonical = 'requesttimeout') or (Canonical = 'pulltimeout') or (Canonical = 'modeltimeout') or
    (Canonical = 'numctx') or (Canonical = 'active') then
  begin
    if not Assigned(AAgent.OllamaManager) then
    begin
      AError := 'agent has no OllamaManager';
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
  else if Canonical = 'systemprompt' then
    AValue := string(AAgent.SystemPrompt)
  else if Canonical = 'maxsteps' then
    AValue := IntToStr(AAgent.MaxSteps)
  else if Canonical = 'maxplanrequests' then
    AValue := IntToStr(AAgent.MaxPlanRequests)
  else if Canonical = 'streaming' then
    AValue := BoolToStrValue(AAgent.Streaming)
  else if Canonical = 'think' then
    AValue := ThinkModeToStr(AAgent.ThinkMode) + ' (available: default, on, off, low, medium, high)'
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
    AError := 'property not readable: ' + Canonical;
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
begin
  Result := False;
  AError := '';
  if not Assigned(AAgent) then
  begin
    AError := 'no agent attached';
    Exit;
  end;
  if not FindProperty(AName, Canonical) then
  begin
    AError := 'unknown property: ' + AName + ', use "help" for list';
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
      AError := 'agent has no OllamaManager';
      Exit;
    end;
    if Canonical = 'baseurl' then
    begin
      if Trim(Value) = '' then
      begin
        AError := 'baseurl cannot be empty';
        Exit;
      end;
      AAgent.OllamaManager.BaseURL := Value;
    end
    else if Canonical = 'keepalive' then
    begin
      if not TryStrToInt(Value, IntVal) then
      begin
        AError := 'keepalive must be an integer';
        Exit;
      end;
      AAgent.OllamaManager.KeepAlive := IntVal;
    end
    else if Canonical = 'connectiontimeout' then
    begin
      if not TryStrToInt(Value, IntVal) or (IntVal < 0) then
      begin
        AError := 'connectiontimeout must be a non-negative integer';
        Exit;
      end;
      AAgent.OllamaManager.ConnectionTimeout := IntVal;
    end
    else if Canonical = 'requesttimeout' then
    begin
      if not TryStrToInt(Value, IntVal) or (IntVal < 0) then
      begin
        AError := 'requesttimeout must be a non-negative integer';
        Exit;
      end;
      AAgent.OllamaManager.RequestTimeout := IntVal;
    end
    else if Canonical = 'pulltimeout' then
    begin
      if not TryStrToInt(Value, IntVal) or (IntVal < 0) then
      begin
        AError := 'pulltimeout must be a non-negative integer';
        Exit;
      end;
      AAgent.OllamaManager.PullTimeout := IntVal;
    end
    else if Canonical = 'modeltimeout' then
    begin
      if not TryStrToInt(Value, IntVal) or (IntVal < 0) then
      begin
        AError := 'modeltimeout must be a non-negative integer';
        Exit;
      end;
      AAgent.OllamaManager.ModelTimeout := IntVal;
    end
    else if Canonical = 'numctx' then
    begin
      if not TryStrToInt(Value, IntVal) or (IntVal < 0) then
      begin
        AError := 'numctx must be a non-negative integer';
        Exit;
      end;
      AAgent.OllamaManager.NumCtx := IntVal;
      AAgent.ContextTotal := IntVal;
    end
    else if Canonical = 'active' then
    begin
      if not ParseBoolValue(Value, BoolVal) then
      begin
        AError := 'active must be on/off, true/false, yes/no';
        Exit;
      end;
      AAgent.OllamaManager.Active := BoolVal;
    end;
  end
  // Agent-owned properties
  else if Canonical = 'model' then
    AAgent.ModelName := Value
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
        AError := 'usage: set systemprompt from <filename>';
        Exit;
      end;
      if not FileExists(RestValue) then
      begin
        AError := 'file not found: ' + RestValue;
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
          AError := 'read error: ' + E.Message;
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
      AError := 'maxsteps must be a non-negative integer';
      Exit;
    end;
    AAgent.MaxSteps := IntVal;
  end
  else if Canonical = 'maxplanrequests' then
  begin
    if not TryStrToInt(Value, IntVal) or (IntVal < 0) then
    begin
      AError := 'maxplanrequests must be a non-negative integer';
      Exit;
    end;
    AAgent.MaxPlanRequests := IntVal;
  end
  else if Canonical = 'streaming' then
  begin
    if not ParseBoolValue(Value, BoolVal) then
    begin
      AError := 'streaming must be on/off, true/false, yes/no';
      Exit;
    end;
    AAgent.Streaming := BoolVal;
  end
  else if Canonical = 'think' then
  begin
    if not ParseThinkMode(Value, ThinkModeVal) then
    begin
      AError := 'think must be default, on, off, low, medium or high';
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
      AError := 'keephistory must be on/off, true/false, yes/no';
      Exit;
    end;
    AAgent.KeepHistory := BoolVal;
  end
  else if Canonical = 'log' then
  begin
    if not ParseBoolValue(Value, BoolVal) then
    begin
      AError := 'log must be on/off, true/false, yes/no';
      Exit;
    end;
    AAgent.Log := BoolVal;
  end
  else if Canonical = 'logtoolresult' then
  begin
    if not ParseBoolValue(Value, BoolVal) then
    begin
      AError := 'logtoolresult must be on/off, true/false, yes/no';
      Exit;
    end;
    AAgent.LogToolResult := BoolVal;
  end
  else if Canonical = 'loadagentsmd' then
  begin
    if not ParseBoolValue(Value, BoolVal) then
    begin
      AError := 'loadagentsmd must be on/off, true/false, yes/no';
      Exit;
    end;
    AAgent.LoadAgentsMd := BoolVal;
  end
  else if Canonical = 'agentsfilename' then
  begin
    if Value = '' then
    begin
      AError := 'agentsfilename cannot be empty';
      Exit;
    end;
    AAgent.AgentsFileName := Value;
  end
  else if Canonical = 'allowaccesstosystem' then
  begin
    if not ParseBoolValue(Value, BoolVal) then
    begin
      AError := 'allowaccesstosystem must be on/off, true/false, yes/no';
      Exit;
    end;
    AAgent.AllowAccessToSystem := BoolVal;
  end
  else if Canonical = 'blocksensitivefiles' then
  begin
    if not ParseBoolValue(Value, BoolVal) then
    begin
      AError := 'blocksensitivefiles must be on/off, true/false, yes/no';
      Exit;
    end;
    AAgent.BlockSensitiveFiles := BoolVal;
  end
  else if Canonical = 'execcommandtimeout' then
  begin
    if not TryStrToInt(Value, IntVal) or (IntVal < 0) then
    begin
      AError := 'execcommandtimeout must be a non-negative integer';
      Exit;
    end;
    AAgent.ExecCommandTimeout := IntVal;
  end
  else if Canonical = 'maxtooloutputbytes' then
  begin
    if not TryStrToInt(Value, IntVal) or (IntVal < 1) or (IntVal > 16 * 1024 * 1024) then
    begin
      AError := 'maxtooloutputbytes must be between 1 and 16777216';
      Exit;
    end;
    AAgent.MaxToolOutputBytes := IntVal;
  end
  else if Canonical = 'previewlimit' then
  begin
    if not TryStrToInt(Value, IntVal) or (IntVal < 0) or ((IntVal > 0) and (IntVal < 5)) then
    begin
      AError := 'previewlimit must be 0 or at least 5';
      Exit;
    end;
    AAgent.PreviewLimit := IntVal;
  end
  else if Canonical = 'web.searchurl' then
    AAgent.WebOptions.SearchUrl := Value
  else if Canonical = 'web.useragent' then
    AAgent.WebOptions.UserAgent := Value
  else if Canonical = 'web.timeout' then
  begin
    if not TryStrToInt(Value, IntVal) or (IntVal < 0) then
    begin
      AError := 'web.timeout must be a non-negative integer';
      Exit;
    end;
    AAgent.WebOptions.RequestTimeout := IntVal;
  end
  else if Canonical = 'web.maxbytes' then
  begin
    if not TryStrToInt(Value, IntVal) or (IntVal <= 0) then
    begin
      AError := 'web.maxbytes must be a positive integer';
      Exit;
    end;
    AAgent.WebOptions.MaxResponseBytes := IntVal;
  end
  else if Canonical = 'web.striphtml' then
  begin
    if not ParseBoolValue(Value, BoolVal) then
    begin
      AError := 'web.striphtml must be on/off, true/false, yes/no';
      Exit;
    end;
    AAgent.WebOptions.StripHtml := BoolVal;
  end
  else if Canonical = 'web.blocklocalhost' then
  begin
    if not ParseBoolValue(Value, BoolVal) then
    begin
      AError := 'web.blocklocalhost must be on/off, true/false, yes/no';
      Exit;
    end;
    AAgent.WebOptions.BlockLocalhost := BoolVal;
  end
  else if Canonical = 'web.blockprivateips' then
  begin
    if not ParseBoolValue(Value, BoolVal) then
    begin
      AError := 'web.blockprivateips must be on/off, true/false, yes/no';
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
      AError := 'skills.searchurl must contain {query}';
      Exit;
    end;
    AAgent.SkillsOptions.SearchUrl := Value;
  end
  else if Canonical = 'skills.downloadurl' then
  begin
    if (Pos('{owner}', Value) = 0) or (Pos('{repository}', Value) = 0) or (Pos('{skill}', Value) = 0) then
    begin
      AError := 'skills.downloadurl must contain {owner}, {repository} and {skill}';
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
      AError := 'skills.timeout must be a positive integer';
      Exit;
    end;
    AAgent.SkillsOptions.RequestTimeout := IntVal;
  end
  else if Canonical = 'skills.maxbytes' then
  begin
    if not TryStrToInt(Value, IntVal) or (IntVal <= 0) then
    begin
      AError := 'skills.maxbytes must be a positive integer';
      Exit;
    end;
    AAgent.SkillsOptions.MaxResponseBytes := IntVal;
  end
  else if Canonical = 'skills.searchlimit' then
  begin
    if not TryStrToInt(Value, IntVal) or (IntVal < 1) or (IntVal > 100) then
    begin
      AError := 'skills.searchlimit must be between 1 and 100';
      Exit;
    end;
    AAgent.SkillsOptions.SearchLimit := IntVal;
  end
  else if Canonical = 'skills.detailedsearch' then
  begin
    case LowerCase(Value) of
      'on', 'true', 'yes', '1': BoolVal := True;
      'off', 'false', 'no', '0': BoolVal := False;
      else
      begin
        AError := 'skills.detailedsearch must be on/off, true/false, yes/no';
        Exit;
      end;
    end;

    AAgent.SkillsOptions.DetailedSearch := BoolVal;
  end
  else
  begin
    AError := 'property not writable: ' + Canonical;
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
    Result := 'foreground ' + TermColorName(APair.Foreground) + ', background ' + TermColorName(APair.Background);
  end;

begin
  Result := False;
  AValue := string.Empty;
  AError := string.Empty;

  if not Assigned(ATermManager) then
  begin
    AError := 'Terminal manager is not assigned';
    Exit;
  end;

  N := LowerCase(Trim(AName));

  if (N = 'color') or (Copy(N, 1, 6) = 'color ') then
  begin
    Role := Trim(Copy(N, 7, MaxInt));

    T := TStringList.Create;
    try
      T.Add('Terminal colors:');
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
          Formatter.AddHeader('Terminal colors');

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

        AError := 'unknown terminal color: ' + Role;
        Exit;
      end;
    finally
      T.Free;
    end;

    Result := True;
    Exit;
  end;

  if N = 'path' then
    AValue := ATermManager.EffectivePath
  else if N = 'shell' then
    AValue := ATermManager.ShellExec
  else if N = 'cursor' then
  begin
    AValue := LowerCase(Copy(GetEnumName(TypeInfo(TTermCursorStyle), Ord(ATermManager.CursorStyle)), 4, MaxInt));

    {$IFDEF WINDOWS}
    AValue := AValue +
      ' (available: default, blinkingblock, steadyblock, blinkingunderline, steadyunderline, blinkingbar, steadybar, thickunderline)';
    {$ELSE}
    AValue := AValue + ' (available: default, blinkingblock, steadyblock, blinkingunderline, steadyunderline, blinkingbar, steadybar)';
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
    AError := 'unknown term property: ' + AName + ', use "help terminal"';
    Exit;
  end;

  Result := True;
end;

function SetTermProperty(ATermManager: TCustomTermManager; const AName, AValue: string; out AError: string): boolean;
var
  N: string;
  IntVal: integer;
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
    AError := 'Terminal manager is not assigned';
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

  if N = 'path' then
  begin
    if V = string.Empty then
    begin
      AError := 'term.path cannot be empty';
      Exit;
    end;
    ATermManager.Path := V;
  end
  else if N = 'shell' then
  begin
    if V = string.Empty then
    begin
      AError := 'term.shell cannot be empty';
      Exit;
    end;
    ATermManager.ShellExec := V;
  end
  else if N = 'cursor' then
  begin
    IntVal := GetEnumValue(TypeInfo(TTermCursorStyle), 'tcs' + V);

    if IntVal < 0 then
    begin
      AError :=
        'term.cursor must be default, blinkingblock, steadyblock, blinkingunderline, steadyunderline, blinkingbar, steadybar or thickunderline';
      Exit;
    end;

    {$IFNDEF WINDOWS}
    if IntVal = Ord(tcsThickUnderline) then
    begin
      AError := 'thickunderline is supported only on Windows';
      Exit;
    end;
    {$ENDIF}

    ATermManager.CursorStyle := TTermCursorStyle(IntVal);
  end
  else if (N = 'showthinking') or (N = 'keepscrollposition') or (N = 'showagentstats') or (N = 'showtooloutput') or
    (N = 'showtoolwrite') or (N = 'showtoolread') then
  begin
    case LowerCase(V) of
      'on', 'true', 'yes', '1': BoolVal := True;
      'off', 'false', 'no', '0': BoolVal := False;
      else
      begin
        AError := 'term.' + N + ' must be on/off, true/false, yes/no';
        Exit;
      end;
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
      AError := 'term.previewreadlimit must be 0 or at least 5';
      Exit;
    end;
    ATermManager.PreviewReadLimit := IntVal;
  end
  else if N = 'agentstatsformat' then
  begin
    if V = string.Empty then
    begin
      AError := 'term.agentstatsformat cannot be empty';
      Exit;
    end;
    ATermManager.AgentStatsFormat := V;
  end
  else if N = 'toolcall' then
  begin
    if V = string.Empty then
    begin
      AError := 'term.toolcall cannot be empty';
      Exit;
    end;
    ATermManager.ToolCall := V;
  end
  else if N = 'thinkinglabel' then
  begin
    if V = string.Empty then
    begin
      AError := 'term.thinkinglabel cannot be empty';
      Exit;
    end;
    ATermManager.ThinkingLabel := V;
  end
  else if N = 'prompt' then
  begin
    if V = string.Empty then
    begin
      AError := 'term.prompt cannot be empty';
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
        AError := 'usage: set term.color <role> [foreground|background] <color>';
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
          AError := 'usage: set term.color markdown.<role> <color>';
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
          AError := 'unknown Markdown color role: ' + Role;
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
            AError := 'usage: set term.color tooloutput.key <color>';
            Exit;
          end;
          ATermManager.Colors.ToolOutput.Key := ColorVal;
        end
        else if Role = 'tooloutput.value' then
        begin
          if (Parts.Count <> 2) or not TryParseTermColor(Parts[1], ColorVal) then
          begin
            AError := 'usage: set term.color tooloutput.value <color>';
            Exit;
          end;
          ATermManager.Colors.ToolOutput.Value := ColorVal;
        end
        else if Role = 'tooloutput.stringvalue' then
        begin
          if (Parts.Count <> 2) or not TryParseTermColor(Parts[1], ColorVal) then
          begin
            AError := 'usage: set term.color tooloutput.stringvalue <color>';
            Exit;
          end;
          ATermManager.Colors.ToolOutput.StringValue := ColorVal;
        end
        else if Role = 'tooloutput.content' then
        begin
          if (Parts.Count <> 2) or not TryParseTermColor(Parts[1], ColorVal) then
          begin
            AError := 'usage: set term.color tooloutput.content <color>';
            Exit;
          end;
          ATermManager.Colors.ToolOutput.Content := ColorVal;
        end
        else
        begin
          if Parts.Count <> 3 then
          begin
            AError := 'usage: set term.color ' + Role + ' [foreground|background] <color>';
            Exit;
          end;

          if not TryParseTermColor(Parts[2], ColorVal) then
          begin
            AError := 'invalid color name';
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
            AError := 'unknown ToolOutput color role: ' + Role;
            Exit;
          end;

          Part := LowerCase(Parts[1]);
          if Part = 'foreground' then
            Pair.Foreground := ColorVal
          else if Part = 'background' then
            Pair.Background := ColorVal
          else
          begin
            AError := 'expected foreground or background';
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
          AError := 'invalid color name';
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
          AError := 'this color role requires foreground or background';
          Exit;
        end;
      end
      else
      begin
        Part := LowerCase(Parts[1]);

        if not TryParseTermColor(Parts[2], ColorVal) then
        begin
          AError := 'invalid color name';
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
          AError := 'unknown color role: ' + Role;
          Exit;
        end;

        if Part = 'foreground' then
          Pair.Foreground := ColorVal
        else if Part = 'background' then
          Pair.Background := ColorVal
        else
        begin
          AError := 'expected foreground or background';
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
      AError := 'term.commandtimeout must be a non-negative integer';
      Exit;
    end;
    ATermManager.CommandTimeout := IntVal;
  end
  else if N = 'escdelay' then
  begin
    if not TryStrToInt(V, IntVal) or (IntVal < 0) then
    begin
      AError := 'term.escdelay must be a non-negative integer';
      Exit;
    end;
    ATermManager.EscDelay := IntVal;
    ATermManager.ResetEscPending;
  end
  else
  begin
    AError := 'unknown term property: ' + AName + ', use "help terminal"';
    Exit;
  end;

  Result := True;
end;

end.
