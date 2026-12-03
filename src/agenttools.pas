unit AgentTools;

{$mode objfpc}{$H+}

interface

uses
  Classes,
  SysUtils,
  fpjson,
  jsonparser,
  OllamaUtils,
  StringHelper;

type
  TAgentToolExecuteEvent = procedure(Sender: TObject; const AArgsJson: string; var AResult: string) of object;
  // Executes a resolved built-in tool
  TAgentToolBuiltInEvent = function(AKind: TAgentToolKind; AArgs: TJSONObject): string of object;
  // Builds an error for an unknown tool
  TAgentToolUnknownEvent = function(const AName: string): string of object;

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

  { Web access tool }
  TAgentWebTool = class(TAgentTool);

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

  { Registry containing the built-in tool definitions }
  TAgentToolRegistry = class
  private
    FTools: TList;
    procedure AddTool(AToolClass: TAgentToolClass; AKind: TAgentToolKind; AFeature: TAgentFeature;
      const AName, ADescription, AParameters: string);
    procedure AddFileTools(const AAgentsFileName: string; AMaxReadFileBytes: integer);
    procedure AddExecTool;
    procedure AddGitTools;
    procedure AddInteractiveTools;
    procedure AddFinishTool;
    procedure AddWebTools;
    function GetTool(AIndex: integer): TAgentTool;
  public
    constructor Create(AFeatures: TAgentFeatures; const AAgentsFileName: string; AMaxReadFileBytes: integer = 50000);
    destructor Destroy; override;
    function FindTool(const AName: string): TAgentTool;
    function BuildToolsSchemaJson(AUserTools: TAgentTools): string;
    function BuildToolsNames(AUserTools: TAgentTools): string;
    property Tools[AIndex: integer]: TAgentTool read GetTool;
    function Count: integer;
  end;

  { Executes built-in and user-defined agent tools }
  TAgentToolExecutor = class
  public
    function Execute(AOwner: TObject; AFeatures: TAgentFeatures; const AAgentsFileName: string;
      AUserTools: TAgentTools; const AName, AArgsJson: string; AOnBuiltIn: TAgentToolBuiltInEvent;
      AOnUnknown: TAgentToolUnknownEvent): string;
  end;

implementation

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

{%Region -fold TAgentToolRegistry }

constructor TAgentToolRegistry.Create(AFeatures: TAgentFeatures; const AAgentsFileName: string; AMaxReadFileBytes: integer);
begin
  inherited Create;
  FTools := TList.Create;

  if afFileTools in AFeatures then
    AddFileTools(AAgentsFileName, AMaxReadFileBytes);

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
end;

destructor TAgentToolRegistry.Destroy;
var
  I: integer;
begin
  for I := 0 to FTools.Count - 1 do
    TAgentTool(FTools[I]).Free;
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

procedure TAgentToolRegistry.AddFileTools(const AAgentsFileName: string; AMaxReadFileBytes: integer);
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
    'Optional max_results limits the number of matches, default 500, maximum 500. ' +
    'Literal by default, but patterns starting with ^ or ending with $ or containing ' +
    '\w, \d or | (alternation) are automatically treated as regex. ' +
    'Skips .git/node_modules/bin/obj. Returns file, line and text per match.',
    '{"type":"object","properties":{"path":{"type":"string","description":"File or directory, default workspace root"},"pattern":{"type":"string","description":"Text or regex pattern to find"},"query":{"type":"string","description":"Alias for pattern"},"max_results":{"type":"integer","description":"Maximum number of matches, default 500, maximum 500"},"recursive":{"type":"boolean","description":"Recurse, default true"},"literal":{"type":"boolean","description":"Force literal match, bypassing auto-regex detection"}}}');

  AddTool(TAgentFileTool, atkReadAgentsMd, FEATURE, 'read_agents_md',
    'Read the nearest ' + AAgentsFileName + ' for the given path, walking up to the workspace root. ' +
    'Returns {found, path, content}. Use before editing files to learn local conventions.',
    '{"type":"object","properties":{"path":{"type":"string","description":"File or directory, default workspace root"}}}');

  AddTool(TAgentFileTool, atkOpenFile, FEATURE, 'open_file',
    'Open a text file and read a specific range of lines. line is 1-based, line_count is the number of lines to read, maximum 5000.',
    '{"type":"object","properties":{"path":{"type":"string","description":"Relative file path"},"line":{"type":"integer","description":"First line, 1-based"},"line_count":{"type":"integer","description":"Number of lines to read, maximum 5000"}},"required":["path","line","line_count"]}');

  AddTool(TAgentFileTool, atkReadFilePreview, FEATURE, 'read_file_preview',
    'Preview a text file: first and last N lines plus total size. Call FIRST on unknown or large (>50KB) files before read_file.',
    '{"type":"object","properties":{"path":{"type":"string","description":"Relative file path"},"head":{"type":"integer","description":"First lines, default 30, max 500"},"tail":{"type":"integer","description":"Last lines, default 30, max 500"}},"required":["path"]}');

  AddTool(TAgentFileTool, atkReadFileLines, FEATURE, 'read_file_lines',
    'Read a line range. Use for files >50KB or after read_file truncation. Up to 5000 lines per call, use increasing start_line for large files.',
    '{"type":"object","properties":{"path":{"type":"string"},"start_line":{"type":"integer","description":"First line, 1-based"},"end_line":{"type":"integer","description":"Last line, inclusive"}},"required":["path"]}');

  AddTool(TAgentFileTool, atkReadFile, FEATURE, 'read_file',
    'Read file contents. Default max_bytes=' + IntToStr(AMaxReadFileBytes) +
    '. max_bytes=0 uses the configured limit; larger requests are capped. ' +
    'Use read_file_preview or read_file_lines for large files. ' + 'Set allow_binary=true only when binary data must be read as text.',
    '{"type":"object","properties":{"path":{"type":"string","description":"Relative file path"},' +
    '"max_bytes":{"type":"integer","description":"Requested bytes, default ' + IntToStr(AMaxReadFileBytes) +
    ', capped by the configured MaxReadFileBytes limit"},' +
    '"allow_binary":{"type":"boolean","description":"Allow reading binary files as text, default false"}},"required":["path"]}');

  AddTool(TAgentFileTool, atkFileInfo, FEATURE, 'file_info',
    'Size, modification time and type of a file or directory',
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
begin
  {$IFDEF WINDOWS}
  AddTool(TAgentExecTool, atkExecCommand, afExecCommand, 'exec_command',
    'Execute a shell command or multi-line script in the current workspace and return combined stdout and stderr. ' +
    'Use cmd for Windows Command Prompt, powershell for Windows PowerShell, or pwsh for PowerShell 7. ' +
    'Use native or omit shell to run with the host configured shell. The default shell is cmd.exe. ' +
    'Choose the shell that matches the command syntax. Scripts may use variables, loops, conditions and error handling.',
    '{"type":"object","properties":{"command":{"type":"string","description":"Command or multi-line script to execute"},"shell":{"type":"string","enum":["native","cmd","powershell","pwsh"],"description":"Shell to execute; native or omitted uses the configured shell"}},"required":["command"]}');
  {$ELSE}
  AddTool(TAgentExecTool, atkExecCommand, afExecCommand, 'exec_command',
    'Execute a shell command or multi-line script in the current workspace and return combined stdout and stderr. ' +
    'Use sh, bash, zsh or fish to select a Linux shell. Use native or omit shell to run with the host configured shell. ' +
    'Choose the shell that matches the command syntax. Scripts may use variables, loops, conditions and error handling.',
    '{"type":"object","properties":{"command":{"type":"string","description":"Command or multi-line script to execute"},"shell":{"type":"string","enum":["native","sh","bash","zsh","fish"],"description":"Shell to execute; native or omitted uses the configured shell"}},"required":["command"]}');
  {$ENDIF}
end;

procedure TAgentToolRegistry.AddGitTools;
begin
  AddTool(TAgentGitTool, atkGitStatus, afGit, 'git_status',
    'Show working tree status as porcelain output', '{"type":"object","properties":{}}');
  AddTool(TAgentGitTool, atkGitDiff, afGit, 'git_diff',
    'Show diff of working tree, optionally limited to one path',
    '{"type":"object","properties":{"path":{"type":"string"}}}');
  AddTool(TAgentGitTool, atkGitLog, afGit, 'git_log',
    'Show recent commit history as one-line log',
    '{"type":"object","properties":{"limit":{"type":"integer","description":"Number of commits, default 20"}}}');
  AddTool(TAgentGitTool, atkGitCommit, afGit, 'git_commit',
    'Stage all changes and create a commit with the given message',
    '{"type":"object","properties":{"message":{"type":"string"}},"required":["message"]}');
end;

procedure TAgentToolRegistry.AddInteractiveTools;
begin
  AddTool(TAgentInteractiveTool, atkAskUser, afInteractive, 'ask_user',
    'Ask the user a question and wait for the answer before continuing',
    '{"type":"object","properties":{"question":{"type":"string"}},"required":["question"]}');
end;

procedure TAgentToolRegistry.AddFinishTool;
begin
  AddTool(TAgentFinishTool, atkFinish, afFinish, 'finish',
    'Declare the task complete. Put the full final answer in the regular message content BEFORE calling this tool. This tool takes no arguments and only signals completion.',
    '{"type":"object","properties":{}}');
end;

procedure TAgentToolRegistry.AddWebTools;
begin
  AddTool(TAgentWebTool, atkWebFetch, afWebTools, 'web_fetch',
    'Fetch content of an http or https URL using GET, returns plain text or HTML stripped',
    '{"type":"object","properties":{"url":{"type":"string","description":"Full URL including scheme"}},"required":["url"]}');
  AddTool(TAgentWebTool, atkWebSearch, afWebTools, 'web_search',
    'Search the web using the configured search engine and return results page text',
    '{"type":"object","properties":{"query":{"type":"string","description":"Search query"}},"required":["query"]}');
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

function TAgentToolExecutor.Execute(AOwner: TObject; AFeatures: TAgentFeatures; const AAgentsFileName: string;
  AUserTools: TAgentTools; const AName, AArgsJson: string; AOnBuiltIn: TAgentToolBuiltInEvent;
  AOnUnknown: TAgentToolUnknownEvent): string;
var
  I, P: integer;
  Args: TJSONObject;
  CleanName: string;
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
  Registry := nil;
  try
    try
      Args := GetJSON(AArgsJson) as TJSONObject;
    except
      Args := nil;
    end;

    // User-defined tools have priority over built-in tools
    if AUserTools <> nil then
      for I := 0 to AUserTools.Count - 1 do
      begin
        if AUserTools[I].Name = CleanName then
        begin
          Result := string.Empty;
          if Assigned(AUserTools[I].OnExecute) then
            AUserTools[I].OnExecute(AOwner, AArgsJson, Result);
          Exit;
        end;
      end;

    CleanName := NormalizeAgentToolName(CleanName);

    Registry := TAgentToolRegistry.Create(AFeatures, AAgentsFileName);
    Tool := Registry.FindTool(CleanName);

    if Tool = nil then
    begin
      if Assigned(AOnUnknown) then
        Result := AOnUnknown(CleanName)
      else
        Result := '{"error": "unknown tool: ' + CleanName + '"}';
      Exit;
    end;

    if Assigned(AOnBuiltIn) then
      Result := AOnBuiltIn(Tool.Kind, Args)
    else
      Result := '{"error": "tool executor is not assigned"}';
  finally
    Registry.Free;
    Args.Free;
  end;
end;

{%EndRegion}

end.
