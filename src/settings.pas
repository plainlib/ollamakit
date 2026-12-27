//-----------------------------------------------------------------------------------
//  OllamaKit Package © 2026 by Alexander Tverskoy
//  Licensed under the MIT License
//  You may obtain a copy of the License at https://opensource.org/licenses/MIT
//-----------------------------------------------------------------------------------

unit Settings;

{$mode ObjFPC}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, TypInfo, fpjson, jsonparser,
  OllamaManager, OllamaAgent, TermManager, OllamaUtils, OllamaConsts, OSUtils;

// Returns the root directory containing all projects
function GetProjectsDirectory(const AAppName: string): string;

// Returns the directory of the specified project
function GetProjectDirectory(const AAppName, AName: string): string;

// Returns the chat directory of the specified project
function GetProjectChatsDirectory(const AAppName, AName: string): string;

// Deletes a project directory and all its contents
function DeleteProjectDirectory(const ADirectory: string): boolean;

// Returns a safe chat file name based on its name and ID
function GetProjectChatFileName(AChat: TAgentChat): string;

// Saves one OllamaManager section
function SaveManagerSettings(AManager: TCustomOllamaManager): boolean;

// Saves one OllamaAgent section
function SaveAgentSettings(AAgent: TCustomOllamaAgent): boolean;

// Saves one TermManager section
function SaveTermSettings(ATermManager: TCustomTermManager): boolean;

// Loads manager settings
function LoadManagerSettings(AManager: TCustomOllamaManager): boolean;

// Loads agent settings
function LoadAgentSettings(AAgent: TCustomOllamaAgent; ARestoreActiveChat: boolean = False): boolean;

// Loads terminal settings
function LoadTermSettings(ATermManager: TCustomTermManager): boolean;

// Saves all enabled component configurations
function SaveSettings(AManager: TCustomOllamaManager; AAgent: TCustomOllamaAgent; ATermManager: TCustomTermManager): boolean;

// Loads all enabled component configurations
function LoadSettings(AManager: TCustomOllamaManager; AAgent: TCustomOllamaAgent; ATermManager: TCustomTermManager;
  out FirstRun: boolean; ARestoreActiveChat: boolean = False): boolean;

implementation

// Get the name of the settings file
function GetSettingsFileName(const AAppName: string): string;
begin
  Result := TOS.GetSettingsDirectory(AAppName, LowerCase(AAppName) + '.json', LowerCase(AAppName) + '.json');

  if not FileExists(Result) then
    Result := TOS.GetSettingsDirectory(AAppName, 'ollama_settings.json', 'ollama_settings.json');
end;

// Reads the settings root and returns an empty object when the file does not exist
function ReadSettings(const AAppName: string): TJSONObject;
var
  FileName: string;
  Data: TJSONData;
  FileData: TStringList;
begin
  Result := TJSONObject.Create;
  FileName := GetSettingsFileName(AAppName);

  if not FileExists(FileName) then
    Exit;

  FileData := TStringList.Create;
  try
    FileData.LoadFromFile(FileName);
    Data := GetJSON(FileData.Text);
    try
      if Data.JSONType = jtObject then
      begin
        Result.Free;
        Result := TJSONObject(Data.Clone);
      end;
    finally
      Data.Free;
    end;
  finally
    FileData.Free;
  end;
end;

// Writes the settings root without changing unrelated sections
function WriteSettings(const AAppName: string; ARoot: TJSONObject): boolean;
var
  FileName: string;
  FileData: TStringList;
begin
  Result := False;
  FileName := GetSettingsFileName(AAppName);

  try
    FileData := TStringList.Create;
    try
      FileData.Text := ARoot.FormatJSON;
      FileData.SaveToFile(FileName);
      Result := True;
    finally
      FileData.Free;
    end;
  except
    Result := False;
  end;
end;

// Replaces one component section and preserves all other settings
function SaveSection(const AAppName, ASection: string; AData: TJSONObject): boolean;
var
  Root: TJSONObject;
begin
  Result := False;

  if (AAppName = string.Empty) or (AData = nil) then
    Exit;

  Root := ReadSettings(AAppName);
  try
    Root.Delete(ASection);
    Root.Add(ASection, TJSONObject(AData.Clone));
    Result := WriteSettings(AAppName, Root);
  finally
    Root.Free;
  end;
end;

// Returns a component section from the settings root
function FindSection(const AAppName, ASection: string; out ARoot: TJSONObject; out ASectionData: TJSONObject): boolean;
var
  Data: TJSONData;
begin
  ARoot := nil;
  ASectionData := nil;
  Result := False;

  if AAppName = string.Empty then
    Exit;

  ARoot := ReadSettings(AAppName);
  Data := ARoot.Find(ASection);

  if (Data = nil) or (Data.JSONType <> jtObject) then
    Exit;

  ASectionData := TJSONObject(Data);
  Result := True;
end;

// Reads a string property when it exists
function ReadString(AData: TJSONObject; const AName, ADefault: string): string;
var
  V: TJSONData;
begin
  Result := ADefault;
  V := AData.Find(AName);
  if V <> nil then
    Result := V.AsString;
end;

// Reads an integer property when it exists
function ReadInteger(AData: TJSONObject; const AName: string; ADefault: integer): integer;
var
  V: TJSONData;
begin
  Result := ADefault;
  V := AData.Find(AName);
  if V <> nil then
    Result := V.AsInteger;
end;

// Reads a boolean property when it exists
function ReadBoolean(AData: TJSONObject; const AName: string; ADefault: boolean): boolean;
var
  V: TJSONData;
begin
  Result := ADefault;
  V := AData.Find(AName);
  if V <> nil then
    Result := V.AsBoolean;
end;

// Returns a stable name for a console color
function ConsoleColorName(AColor: TConsoleColor): string;
begin
  Result := GetEnumName(TypeInfo(TConsoleColor), Ord(AColor));
end;

// Loads a console color by its stable name
function LoadConsoleColor(AData: TJSONData; ADefault: TConsoleColor): TConsoleColor;
var
  ColorIndex: integer;
begin
  Result := ADefault;

  if AData = nil then
    Exit;

  ColorIndex := GetEnumValue(TypeInfo(TConsoleColor), AData.AsString);
  if ColorIndex >= 0 then
    Result := TConsoleColor(ColorIndex);
end;

// Saves a foreground and background color pair
procedure SaveColorPair(AColors: TJSONObject; const AName: string; APair: TConsoleColorPair);
var
  Pair: TJSONObject;
begin
  Pair := TJSONObject.Create;
  Pair.Add('Background', ConsoleColorName(APair.Background));
  Pair.Add('Foreground', ConsoleColorName(APair.Foreground));
  AColors.Add(AName, Pair);
end;

// Restores a foreground and background color pair
procedure LoadColorPair(AColors: TJSONObject; const AName: string; APair: TConsoleColorPair);
var
  PairData, V: TJSONData;
begin
  PairData := AColors.Find(AName);
  if (PairData = nil) or (PairData.JSONType <> jtObject) then
    Exit;

  V := TJSONObject(PairData).Find('Background');
  APair.Background := LoadConsoleColor(V, APair.Background);

  V := TJSONObject(PairData).Find('Foreground');
  APair.Foreground := LoadConsoleColor(V, APair.Foreground);
end;

// Saves the manager configuration
function BuildManagerSettings(AManager: TCustomOllamaManager): TJSONObject;
var
  Arr: TJSONArray;
  I: integer;
begin
  Result := TJSONObject.Create;

  Result.Add('BaseURL', AManager.BaseURL);
  Result.Add('KeepAlive', AManager.KeepAlive);
  Result.Add('AutoRefresh', AManager.AutoRefresh);
  Result.Add('ConnectionTimeout', AManager.ConnectionTimeout);
  Result.Add('RequestTimeout', AManager.RequestTimeout);
  Result.Add('ModelTimeout', AManager.ModelTimeout);
  Result.Add('PullTimeout', AManager.PullTimeout);
  Result.Add('NumCtx', AManager.NumCtx);
  Result.Add('Active', AManager.Active);

  // Save model groups
  Arr := TJSONArray.Create;
  for I := 0 to AManager.Groups.Count - 1 do
    Arr.Add(AManager.Groups[I]);
  Result.Add('Groups', Arr);

  // Save favorite models
  Arr := TJSONArray.Create;
  for I := 0 to AManager.Favorites.Count - 1 do
    Arr.Add(AManager.Favorites[I]);
  Result.Add('Favorites', Arr);

  // Save model aliases
  Arr := TJSONArray.Create;
  for I := 0 to AManager.ModelAliases.Count - 1 do
    Arr.Add(AManager.ModelAliases[I]);
  Result.Add('ModelAliases', Arr);

  // Save pull history
  Arr := TJSONArray.Create;
  for I := 0 to AManager.PullHistory.Count - 1 do
    Arr.Add(AManager.PullHistory[I]);
  Result.Add('PullHistory', Arr);

  // Save model test results
  Arr := TJSONArray.Create;
  for I := 0 to AManager.TestResults.Count - 1 do
    Arr.Add(AManager.TestResults[I]);
  Result.Add('TestResults', Arr);

  // Save pending pull operations
  Arr := TJSONArray.Create;
  for I := 0 to AManager.PendingPulls.Count - 1 do
    Arr.Add(AManager.PendingPulls[I]);
  Result.Add('PendingPulls', Arr);
end;

// Saves the agent configuration
function BuildAgentSettings(AAgent: TCustomOllamaAgent): TJSONObject;
var
  Web, Skills: TJSONObject;
  Arr: TJSONArray;
  F: TAgentFeature;
  I: integer;
begin
  Result := TJSONObject.Create;

  Result.Add('ModelName', AAgent.ModelName);
  Result.Add('SystemPrompt', AAgent.SystemPrompt);
  Result.Add('ProjectName', AAgent.ProjectName);
  Result.Add('DefaultProject', AAgent.DefaultProject);
  Result.Add('DefaultChat', AAgent.DefaultChat);
  Result.Add('ThinkMode', GetEnumName(TypeInfo(TOllamaThinkMode), Ord(AAgent.ThinkMode)));
  Result.Add('ExecCommandTimeout', AAgent.ExecCommandTimeout);
  Result.Add('MaxSteps', AAgent.MaxSteps);
  Result.Add('MaxPlanRequests', AAgent.MaxPlanRequests);
  Result.Add('RequestTimeout', AAgent.RequestTimeout);
  Result.Add('Streaming', AAgent.Streaming);
  Result.Add('KeepHistory', AAgent.KeepHistory);
  Result.Add('Log', AAgent.Log);
  Result.Add('LogToolResult', AAgent.LogToolResult);
  Result.Add('LoadAgentsMd', AAgent.LoadAgentsMd);
  Result.Add('AgentsFileName', AAgent.AgentsFileName);
  Result.Add('AllowAccessToSystem', AAgent.AllowAccessToSystem);
  Result.Add('BlockSensitiveFiles', AAgent.BlockSensitiveFiles);
  Result.Add('PreviewLimit', AAgent.PreviewLimit);
  Result.Add('MaxToolOutputBytes', AAgent.MaxToolOutputBytes);
  Result.Add('ContextTotal', AAgent.ContextTotal);
  Result.Add('ContextStrategy', ContextStrategyToString(AAgent.ContextStrategy));
  Result.Add('ContextReserve', AAgent.ContextReserve);

  Arr := TJSONArray.Create;
  for F := Low(TAgentFeature) to High(TAgentFeature) do
    if F in AAgent.EnabledTools then
      Arr.Add(FEATURE_NAMES[F]);
  Result.Add('EnabledTools', Arr);

  Web := TJSONObject.Create;
  Web.Add('SearchUrl', AAgent.WebOptions.SearchUrl);
  Web.Add('UserAgent', AAgent.WebOptions.UserAgent);
  Web.Add('RequestTimeout', AAgent.WebOptions.RequestTimeout);
  Web.Add('MaxResponseBytes', AAgent.WebOptions.MaxResponseBytes);
  Web.Add('StripHtml', AAgent.WebOptions.StripHtml);
  Web.Add('BlockLocalhost', AAgent.WebOptions.BlockLocalhost);
  Web.Add('BlockPrivateIPs', AAgent.WebOptions.BlockPrivateIPs);

  Arr := TJSONArray.Create;
  for I := 0 to AAgent.WebOptions.AllowedHosts.Count - 1 do
    Arr.Add(AAgent.WebOptions.AllowedHosts[I]);
  Web.Add('AllowedHosts', Arr);
  Result.Add('WebOptions', Web);

  Skills := TJSONObject.Create;
  Skills.Add('SearchUrl', AAgent.SkillsOptions.SearchUrl);
  Skills.Add('DownloadUrl', AAgent.SkillsOptions.DownloadUrl);
  Skills.Add('UserAgent', AAgent.SkillsOptions.UserAgent);
  Skills.Add('RequestTimeout', AAgent.SkillsOptions.RequestTimeout);
  Skills.Add('MaxResponseBytes', AAgent.SkillsOptions.MaxResponseBytes);
  Skills.Add('SearchLimit', AAgent.SkillsOptions.SearchLimit);
  Skills.Add('DetailedSearch', AAgent.SkillsOptions.DetailedSearch);
  Result.Add('SkillsOptions', Skills);
end;

// Saves the terminal color configuration
function BuildTermColors(ATermManager: TCustomTermManager): TJSONObject;
var
  ToolOutput, Markdown: TJSONObject;
begin
  Result := TJSONObject.Create;

  Result.Add('DefaultText', ConsoleColorName(ATermManager.Colors.DefaultText));
  Result.Add('ThinkingText', ConsoleColorName(ATermManager.Colors.ThinkingText));

  SaveColorPair(Result, 'WelcomeBadge', ATermManager.Colors.WelcomeBadge);
  SaveColorPair(Result, 'ThinkingBadge', ATermManager.Colors.ThinkingBadge);
  SaveColorPair(Result, 'ErrorBadge', ATermManager.Colors.ErrorBadge);
  SaveColorPair(Result, 'WarnBadge', ATermManager.Colors.WarnBadge);
  SaveColorPair(Result, 'AgentDoneBadge', ATermManager.Colors.AgentDoneBadge);
  SaveColorPair(Result, 'PromptInput', ATermManager.Colors.PromptInput);
  SaveColorPair(Result, 'Log', ATermManager.Colors.Log);
  SaveColorPair(Result, 'PlanBadge', ATermManager.Colors.PlanBadge);

  Result.Add('PlanText', ConsoleColorName(ATermManager.Colors.PlanText));
  Result.Add('PlanCompleted', ConsoleColorName(ATermManager.Colors.PlanCompleted));

  ToolOutput := TJSONObject.Create;
  SaveColorPair(ToolOutput, 'ToolBadge', ATermManager.Colors.ToolOutput.ToolBadge);
  SaveColorPair(ToolOutput, 'ToolReadOp', ATermManager.Colors.ToolOutput.ToolReadOp);
  SaveColorPair(ToolOutput, 'ToolWriteOp', ATermManager.Colors.ToolOutput.ToolWriteOp);
  SaveColorPair(ToolOutput, 'PreviewAdded', ATermManager.Colors.ToolOutput.PreviewAdded);
  SaveColorPair(ToolOutput, 'PreviewRemoved', ATermManager.Colors.ToolOutput.PreviewRemoved);
  SaveColorPair(ToolOutput, 'PreviewLineNumber', ATermManager.Colors.ToolOutput.PreviewLineNumber);
  SaveColorPair(ToolOutput, 'PreviewAddedMarker', ATermManager.Colors.ToolOutput.PreviewAddedMarker);
  SaveColorPair(ToolOutput, 'PreviewRemovedMarker', ATermManager.Colors.ToolOutput.PreviewRemovedMarker);

  ToolOutput.Add('Key', ConsoleColorName(ATermManager.Colors.ToolOutput.Key));
  ToolOutput.Add('Value', ConsoleColorName(ATermManager.Colors.ToolOutput.Value));
  ToolOutput.Add('StringValue', ConsoleColorName(ATermManager.Colors.ToolOutput.StringValue));
  ToolOutput.Add('Content', ConsoleColorName(ATermManager.Colors.ToolOutput.Content));
  ToolOutput.Add('PreviewText', ConsoleColorName(ATermManager.Colors.ToolOutput.PreviewText));
  Result.Add('ToolOutput', ToolOutput);

  Markdown := TJSONObject.Create;
  Markdown.Add('Marker', ConsoleColorName(ATermManager.Colors.Markdown.Marker));
  Markdown.Add('Bold', ConsoleColorName(ATermManager.Colors.Markdown.Bold));
  Markdown.Add('Italic', ConsoleColorName(ATermManager.Colors.Markdown.Italic));
  Markdown.Add('Strikethrough', ConsoleColorName(ATermManager.Colors.Markdown.Strikethrough));
  Markdown.Add('InlineCode', ConsoleColorName(ATermManager.Colors.Markdown.InlineCode));
  Markdown.Add('FencedCode', ConsoleColorName(ATermManager.Colors.Markdown.FencedCode));
  Markdown.Add('Highlight', ConsoleColorName(ATermManager.Colors.Markdown.Highlight));
  Markdown.Add('Heading', ConsoleColorName(ATermManager.Colors.Markdown.Heading));
  Markdown.Add('Quote', ConsoleColorName(ATermManager.Colors.Markdown.Quote));
  Markdown.Add('ListMarker', ConsoleColorName(ATermManager.Colors.Markdown.ListMarker));
  Markdown.Add('LinkText', ConsoleColorName(ATermManager.Colors.Markdown.LinkText));
  Markdown.Add('LinkUrl', ConsoleColorName(ATermManager.Colors.Markdown.LinkUrl));
  Result.Add('Markdown', Markdown);
end;

// Saves the terminal configuration
function BuildTermSettings(ATermManager: TCustomTermManager): TJSONObject;
begin
  Result := TJSONObject.Create;

  Result.Add('Path', ATermManager.Path);
  Result.Add('Language', ATermManager.Language);
  Result.Add('KeepScrollPosition', ATermManager.KeepScrollPosition);
  Result.Add('EscDelay', ATermManager.EscDelay);
  Result.Add('ShowThinking', ATermManager.ShowThinking);
  Result.Add('ShowAgentStats', ATermManager.ShowAgentStats);
  Result.Add('ShowToolOutput', ATermManager.ShowToolOutput);
  Result.Add('ShowToolRead', ATermManager.ShowToolRead);
  Result.Add('ShowToolWrite', ATermManager.ShowToolWrite);
  Result.Add('PreviewReadLimit', ATermManager.PreviewReadLimit);
  Result.Add('ShellExec', ATermManager.ShellExec);
  Result.Add('CommandTimeout', ATermManager.CommandTimeout);
  Result.Add('AgentStatsFormat', ATermManager.AgentStatsFormat);
  Result.Add('Prompt', ATermManager.Prompt);
  Result.Add('ThinkingLabel', ATermManager.ThinkingLabel);
  Result.Add('ToolCall', ATermManager.ToolCall);
  Result.Add('CursorStyle', GetEnumName(TypeInfo(TTermCursorStyle), Ord(ATermManager.CursorStyle)));
  Result.Add('Colors', BuildTermColors(ATermManager));
end;

// Loads terminal color settings
procedure LoadTermColors(AColors: TJSONObject; ATermManager: TCustomTermManager);
var
  V, Sub: TJSONData;
begin
  V := AColors.Find('DefaultText');
  ATermManager.Colors.DefaultText :=
    LoadConsoleColor(V, ATermManager.Colors.DefaultText);

  V := AColors.Find('ThinkingText');
  ATermManager.Colors.ThinkingText :=
    LoadConsoleColor(V, ATermManager.Colors.ThinkingText);

  LoadColorPair(AColors, 'WelcomeBadge', ATermManager.Colors.WelcomeBadge);
  LoadColorPair(AColors, 'ThinkingBadge', ATermManager.Colors.ThinkingBadge);
  LoadColorPair(AColors, 'ErrorBadge', ATermManager.Colors.ErrorBadge);
  LoadColorPair(AColors, 'WarnBadge', ATermManager.Colors.WarnBadge);
  LoadColorPair(AColors, 'AgentDoneBadge', ATermManager.Colors.AgentDoneBadge);
  LoadColorPair(AColors, 'PromptInput', ATermManager.Colors.PromptInput);
  LoadColorPair(AColors, 'Log', ATermManager.Colors.Log);
  LoadColorPair(AColors, 'PlanBadge', ATermManager.Colors.PlanBadge);

  V := AColors.Find('PlanText');
  ATermManager.Colors.PlanText :=
    LoadConsoleColor(V, ATermManager.Colors.PlanText);

  V := AColors.Find('PlanCompleted');
  ATermManager.Colors.PlanCompleted :=
    LoadConsoleColor(V, ATermManager.Colors.PlanCompleted);

  V := AColors.Find('ToolOutput');
  if (V <> nil) and (V.JSONType = jtObject) then
  begin
    LoadColorPair(TJSONObject(V), 'ToolBadge', ATermManager.Colors.ToolOutput.ToolBadge);
    LoadColorPair(TJSONObject(V), 'ToolReadOp', ATermManager.Colors.ToolOutput.ToolReadOp);
    LoadColorPair(TJSONObject(V), 'ToolWriteOp', ATermManager.Colors.ToolOutput.ToolWriteOp);
    LoadColorPair(TJSONObject(V), 'PreviewAdded', ATermManager.Colors.ToolOutput.PreviewAdded);
    LoadColorPair(TJSONObject(V), 'PreviewRemoved', ATermManager.Colors.ToolOutput.PreviewRemoved);
    LoadColorPair(TJSONObject(V), 'PreviewLineNumber', ATermManager.Colors.ToolOutput.PreviewLineNumber);
    LoadColorPair(TJSONObject(V), 'PreviewAddedMarker', ATermManager.Colors.ToolOutput.PreviewAddedMarker);
    LoadColorPair(TJSONObject(V), 'PreviewRemovedMarker', ATermManager.Colors.ToolOutput.PreviewRemovedMarker);

    Sub := TJSONObject(V).Find('Key');
    ATermManager.Colors.ToolOutput.Key :=
      LoadConsoleColor(Sub, ATermManager.Colors.ToolOutput.Key);
    Sub := TJSONObject(V).Find('Value');
    ATermManager.Colors.ToolOutput.Value :=
      LoadConsoleColor(Sub, ATermManager.Colors.ToolOutput.Value);
    Sub := TJSONObject(V).Find('StringValue');
    ATermManager.Colors.ToolOutput.StringValue :=
      LoadConsoleColor(Sub, ATermManager.Colors.ToolOutput.StringValue);
    Sub := TJSONObject(V).Find('Content');
    ATermManager.Colors.ToolOutput.Content :=
      LoadConsoleColor(Sub, ATermManager.Colors.ToolOutput.Content);
    Sub := TJSONObject(V).Find('PreviewText');
    ATermManager.Colors.ToolOutput.PreviewText :=
      LoadConsoleColor(Sub, ATermManager.Colors.ToolOutput.PreviewText);
  end;

  V := AColors.Find('Markdown');
  if (V <> nil) and (V.JSONType = jtObject) then
  begin
    Sub := TJSONObject(V).Find('Marker');
    ATermManager.Colors.Markdown.Marker := LoadConsoleColor(Sub, ATermManager.Colors.Markdown.Marker);
    Sub := TJSONObject(V).Find('Bold');
    ATermManager.Colors.Markdown.Bold := LoadConsoleColor(Sub, ATermManager.Colors.Markdown.Bold);
    Sub := TJSONObject(V).Find('Italic');
    ATermManager.Colors.Markdown.Italic := LoadConsoleColor(Sub, ATermManager.Colors.Markdown.Italic);
    Sub := TJSONObject(V).Find('Strikethrough');
    ATermManager.Colors.Markdown.Strikethrough := LoadConsoleColor(Sub, ATermManager.Colors.Markdown.Strikethrough);
    Sub := TJSONObject(V).Find('InlineCode');
    ATermManager.Colors.Markdown.InlineCode := LoadConsoleColor(Sub, ATermManager.Colors.Markdown.InlineCode);
    Sub := TJSONObject(V).Find('FencedCode');
    ATermManager.Colors.Markdown.FencedCode := LoadConsoleColor(Sub, ATermManager.Colors.Markdown.FencedCode);
    Sub := TJSONObject(V).Find('Highlight');
    ATermManager.Colors.Markdown.Highlight := LoadConsoleColor(Sub, ATermManager.Colors.Markdown.Highlight);
    Sub := TJSONObject(V).Find('Heading');
    ATermManager.Colors.Markdown.Heading := LoadConsoleColor(Sub, ATermManager.Colors.Markdown.Heading);
    Sub := TJSONObject(V).Find('Quote');
    ATermManager.Colors.Markdown.Quote := LoadConsoleColor(Sub, ATermManager.Colors.Markdown.Quote);
    Sub := TJSONObject(V).Find('ListMarker');
    ATermManager.Colors.Markdown.ListMarker := LoadConsoleColor(Sub, ATermManager.Colors.Markdown.ListMarker);
    Sub := TJSONObject(V).Find('LinkText');
    ATermManager.Colors.Markdown.LinkText := LoadConsoleColor(Sub, ATermManager.Colors.Markdown.LinkText);
    Sub := TJSONObject(V).Find('LinkUrl');
    ATermManager.Colors.Markdown.LinkUrl := LoadConsoleColor(Sub, ATermManager.Colors.Markdown.LinkUrl);
  end;
end;

// Returns a filesystem-safe directory name for a project
function GetProjectDirectoryName(const AName: string): string;
var
  I: integer;
begin
  Result := Trim(AName);

  for I := 1 to Length(Result) do
    if (Ord(Result[I]) < 32) or (Pos(Result[I], '<>:"/\|?*') > 0) then
      Result[I] := '_';

  while (Result <> string.Empty) and (Result[Length(Result)] in ['.', ' ']) do
    Delete(Result, Length(Result), 1);

  if Result = string.Empty then
    Result := 'default';
end;

function GetProjectsDirectory(const AAppName: string): string;
begin
  Result := IncludeTrailingPathDelimiter(ExtractFilePath(GetSettingsFileName(AAppName))) + 'projects';
  ForceDirectories(Result);
end;

function GetProjectDirectory(const AAppName, AName: string): string;
begin
  Result := IncludeTrailingPathDelimiter(GetProjectsDirectory(AAppName)) + GetProjectDirectoryName(AName);
end;

function GetProjectChatsDirectory(const AAppName, AName: string): string;
begin
  Result := IncludeTrailingPathDelimiter(GetProjectDirectory(AAppName, AName)) + 'chats';
  ForceDirectories(Result);
end;

function DeleteProjectDirectory(const ADirectory: string): boolean;
var
  SearchRec: TSearchRec;
  FindResult: integer;
  ItemName: string;
begin
  Result := False;

  if not DirectoryExists(ADirectory) then
    Exit;

  FindResult := FindFirst(IncludeTrailingPathDelimiter(ADirectory) + '*', faAnyFile, SearchRec);
  if FindResult = 0 then
  try
    repeat
      if (SearchRec.Name = '.') or (SearchRec.Name = '..') then
        Continue;

      ItemName := IncludeTrailingPathDelimiter(ADirectory) + SearchRec.Name;

      if (SearchRec.Attr and faDirectory) <> 0 then
      begin
        if not DeleteProjectDirectory(ItemName) then
          Exit;
      end
      else if not DeleteFile(ItemName) then
        Exit;

    until FindNext(SearchRec) <> 0;
  finally
    FindClose(SearchRec);
  end;

  Result := RemoveDir(ADirectory);
end;

function GetProjectChatFileName(AChat: TAgentChat): string;
var
  S: string;
  I: integer;
begin
  S := Trim(AChat.Name);

  for I := 1 to Length(S) do
    if (Ord(S[I]) < 32) or (Pos(S[I], '<>:"/\|?*') > 0) then
      S[I] := '_';

  while (S <> string.Empty) and (S[Length(S)] in ['.', ' ']) do
    Delete(S, Length(S), 1);

  if S = string.Empty then
    S := 'chat';

  Result := S + '-' + IntToStr(AChat.ID) + '.json';
end;

function SaveManagerSettings(AManager: TCustomOllamaManager): boolean;
var
  Data: TJSONObject;
begin
  Result := False;
  if not Assigned(AManager) or not AManager.SaveConfig then
    Exit(True);

  Data := BuildManagerSettings(AManager);
  try
    Result := SaveSection(AManager.AppName, 'OllamaManager', Data);
  finally
    Data.Free;
  end;
end;

function SaveAgentSettings(AAgent: TCustomOllamaAgent): boolean;
var
  Data: TJSONObject;
begin
  Result := False;
  if not Assigned(AAgent) or not AAgent.SaveConfig then
    Exit(True);

  Data := BuildAgentSettings(AAgent);
  try
    Result := SaveSection(AAgent.AppName, 'OllamaAgent', Data);
  finally
    Data.Free;
  end;
end;

function SaveTermSettings(ATermManager: TCustomTermManager): boolean;
var
  Data: TJSONObject;
begin
  Result := False;
  if not Assigned(ATermManager) or not ATermManager.SaveConfig then
    Exit(True);

  Data := BuildTermSettings(ATermManager);
  try
    Result := SaveSection(ATermManager.AppName, 'TermManager', Data);
  finally
    Data.Free;
  end;
end;

function LoadManagerSettings(AManager: TCustomOllamaManager): boolean;
var
  Root: TJSONObject;
  Data: TJSONObject;
  V: TJSONData;
  PullsList: TStringList;
  I: integer;
begin
  Result := False;
  if not Assigned(AManager) or not AManager.SaveConfig then
    Exit(True);

  if not FindSection(AManager.AppName, 'OllamaManager', Root, Data) then
  begin
    if Root = nil then
      Exit(True);

    // Read legacy manager settings from the root
    Data := Root;
  end;

  try
    AManager.BaseURL := ReadString(Data, 'BaseURL', AManager.BaseURL);
    AManager.KeepAlive := ReadInteger(Data, 'KeepAlive', AManager.KeepAlive);
    AManager.AutoRefresh := ReadBoolean(Data, 'AutoRefresh', AManager.AutoRefresh);
    AManager.ConnectionTimeout := ReadInteger(Data, 'ConnectionTimeout', AManager.ConnectionTimeout);
    AManager.RequestTimeout := ReadInteger(Data, 'RequestTimeout', AManager.RequestTimeout);
    AManager.ModelTimeout := ReadInteger(Data, 'ModelTimeout', AManager.ModelTimeout);
    AManager.PullTimeout := ReadInteger(Data, 'PullTimeout', AManager.PullTimeout);
    AManager.NumCtx := ReadInteger(Data, 'NumCtx', AManager.NumCtx);

    // Restore model groups
    V := Data.Find('Groups');
    if (V <> nil) and (V.JSONType = jtArray) then
    begin
      AManager.Groups.Clear;
      for I := 0 to TJSONArray(V).Count - 1 do
        AManager.Groups.Add(TJSONArray(V).Strings[I]);
    end;

    // Restore favorite models
    V := Data.Find('Favorites');
    if (V <> nil) and (V.JSONType = jtArray) then
    begin
      AManager.Favorites.Clear;
      for I := 0 to TJSONArray(V).Count - 1 do
        AManager.Favorites.Add(TJSONArray(V).Strings[I]);
    end;

    // Restore model aliases
    V := Data.Find('ModelAliases');
    if (V <> nil) and (V.JSONType = jtArray) then
    begin
      AManager.ModelAliases.Clear;
      for I := 0 to TJSONArray(V).Count - 1 do
        AManager.ModelAliases.Add(TJSONArray(V).Strings[I]);
    end;

    // Restore pull history
    V := Data.Find('PullHistory');
    if (V <> nil) and (V.JSONType = jtArray) then
    begin
      AManager.PullHistory.Clear;
      for I := 0 to TJSONArray(V).Count - 1 do
        AManager.PullHistory.Add(TJSONArray(V).Strings[I]);
    end;

    // Restore model test results
    V := Data.Find('TestResults');
    if (V <> nil) and (V.JSONType = jtArray) then
    begin
      AManager.TestResults.Clear;
      for I := 0 to TJSONArray(V).Count - 1 do
        AManager.TestResults.Add(TJSONArray(V).Strings[I]);
    end;

    // Restore pending pull operations
    V := Data.Find('PendingPulls');
    if (V <> nil) and (V.JSONType = jtArray) then
    begin
      PullsList := TStringList.Create;
      try
        for I := 0 to TJSONArray(V).Count - 1 do
          PullsList.Add(TJSONArray(V).Strings[I]);

        AManager.PendingPulls := PullsList;
      finally
        PullsList.Free;
      end;
    end;

    // Active is restored last so the final state matches what the user left
    AManager.Active := ReadBoolean(Data, 'Active', AManager.Active);

    Result := True;
  finally
    Root.Free;
  end;
end;

function LoadAgentSettings(AAgent: TCustomOllamaAgent; ARestoreActiveChat: boolean): boolean;
var
  Root: TJSONObject;
  Data: TJSONObject;
  V, A: TJSONData;
  Features: TAgentFeatures;
  Strategy: TAgentContextStrategy;
  F: TAgentFeature;
  I: integer;
  S: string;
begin
  Result := False;
  if not Assigned(AAgent) or not AAgent.SaveConfig then
    Exit(True);

  if not FindSection(AAgent.AppName, 'OllamaAgent', Root, Data) then
  begin
    Root.Free;

    AAgent.ProjectName := 'default';

    if not AAgent.LoadProjectData(AAgent.ProjectName, ARestoreActiveChat) then
      AAgent.SaveProjectData;

    Exit(True);
  end;

  try
    AAgent.ModelName := ReadString(Data, 'ModelName', AAgent.ModelName);
    AAgent.SystemPrompt := ReadString(Data, 'SystemPrompt', AAgent.SystemPrompt);
    AAgent.ProjectName := ReadString(Data, 'ProjectName', AAgent.ProjectName);
    AAgent.DefaultProject := ReadString(Data, 'DefaultProject', AAgent.DefaultProject);
    AAgent.DefaultChat := ReadString(Data, 'DefaultChat', AAgent.DefaultChat);

    V := Data.Find('ThinkMode');
    if V <> nil then
    begin
      I := GetEnumValue(TypeInfo(TOllamaThinkMode), V.AsString);
      if I >= 0 then
        AAgent.ThinkMode := TOllamaThinkMode(I);
    end;

    AAgent.ExecCommandTimeout := ReadInteger(Data, 'ExecCommandTimeout', AAgent.ExecCommandTimeout);
    AAgent.MaxSteps := ReadInteger(Data, 'MaxSteps', AAgent.MaxSteps);
    AAgent.MaxPlanRequests := ReadInteger(Data, 'MaxPlanRequests', AAgent.MaxPlanRequests);
    AAgent.RequestTimeout := ReadInteger(Data, 'RequestTimeout', AAgent.RequestTimeout);
    AAgent.Streaming := ReadBoolean(Data, 'Streaming', AAgent.Streaming);
    AAgent.KeepHistory := ReadBoolean(Data, 'KeepHistory', AAgent.KeepHistory);
    AAgent.Log := ReadBoolean(Data, 'Log', AAgent.Log);
    AAgent.LogToolResult := ReadBoolean(Data, 'LogToolResult', AAgent.LogToolResult);
    AAgent.LoadAgentsMd := ReadBoolean(Data, 'LoadAgentsMd', AAgent.LoadAgentsMd);
    AAgent.AgentsFileName := ReadString(Data, 'AgentsFileName', AAgent.AgentsFileName);
    AAgent.AllowAccessToSystem := ReadBoolean(Data, 'AllowAccessToSystem', AAgent.AllowAccessToSystem);
    AAgent.BlockSensitiveFiles := ReadBoolean(Data, 'BlockSensitiveFiles', AAgent.BlockSensitiveFiles);
    AAgent.PreviewLimit := ReadInteger(Data, 'PreviewLimit', AAgent.PreviewLimit);
    AAgent.MaxToolOutputBytes := ReadInteger(Data, 'MaxToolOutputBytes', AAgent.MaxToolOutputBytes);
    AAgent.ContextTotal := ReadInteger(Data, 'ContextTotal', AAgent.ContextTotal);
    AAgent.ContextReserve := ReadInteger(Data, 'ContextReserve', AAgent.ContextReserve);

    S := ReadString(Data, 'ContextStrategy', string.Empty);
    if (S <> string.Empty) and TryStrToContextStrategy(S, Strategy) then
      AAgent.ContextStrategy := Strategy;

    V := Data.Find('EnabledTools');
    if (V <> nil) and (V.JSONType = jtArray) then
    begin
      Features := [];
      for I := 0 to TJSONArray(V).Count - 1 do
      begin
        S := TJSONArray(V).Strings[I];
        for F := Low(TAgentFeature) to High(TAgentFeature) do
          if FEATURE_NAMES[F] = S then
            Include(Features, F);
      end;
      AAgent.EnabledTools := Features;
    end;

    V := Data.Find('WebOptions');
    if (V <> nil) and (V.JSONType = jtObject) then
    begin
      A := TJSONObject(V).Find('SearchUrl');
      if A <> nil then AAgent.WebOptions.SearchUrl := A.AsString;
      A := TJSONObject(V).Find('UserAgent');
      if A <> nil then AAgent.WebOptions.UserAgent := A.AsString;
      A := TJSONObject(V).Find('RequestTimeout');
      if A <> nil then AAgent.WebOptions.RequestTimeout := A.AsInteger;
      A := TJSONObject(V).Find('MaxResponseBytes');
      if A <> nil then AAgent.WebOptions.MaxResponseBytes := A.AsInteger;
      A := TJSONObject(V).Find('StripHtml');
      if A <> nil then AAgent.WebOptions.StripHtml := A.AsBoolean;
      A := TJSONObject(V).Find('BlockLocalhost');
      if A <> nil then AAgent.WebOptions.BlockLocalhost := A.AsBoolean;
      A := TJSONObject(V).Find('BlockPrivateIPs');
      if A <> nil then AAgent.WebOptions.BlockPrivateIPs := A.AsBoolean;

      A := TJSONObject(V).Find('AllowedHosts');
      if (A <> nil) and (A.JSONType = jtArray) then
      begin
        AAgent.WebOptions.AllowedHosts.Clear;
        for I := 0 to TJSONArray(A).Count - 1 do
          AAgent.WebOptions.AllowedHosts.Add(TJSONArray(A).Strings[I]);
      end;
    end;

    V := Data.Find('SkillsOptions');
    if (V <> nil) and (V.JSONType = jtObject) then
    begin
      A := TJSONObject(V).Find('SearchUrl');
      if A <> nil then AAgent.SkillsOptions.SearchUrl := A.AsString;
      A := TJSONObject(V).Find('DownloadUrl');
      if A <> nil then AAgent.SkillsOptions.DownloadUrl := A.AsString;
      A := TJSONObject(V).Find('UserAgent');
      if A <> nil then AAgent.SkillsOptions.UserAgent := A.AsString;
      A := TJSONObject(V).Find('RequestTimeout');
      if A <> nil then AAgent.SkillsOptions.RequestTimeout := A.AsInteger;
      A := TJSONObject(V).Find('MaxResponseBytes');
      if A <> nil then AAgent.SkillsOptions.MaxResponseBytes := A.AsInteger;
      A := TJSONObject(V).Find('SearchLimit');
      if A <> nil then AAgent.SkillsOptions.SearchLimit := A.AsInteger;
      A := TJSONObject(V).Find('DetailedSearch');
      if A <> nil then AAgent.SkillsOptions.DetailedSearch := A.AsBoolean;
    end;

    if AAgent.ProjectName = string.Empty then
      AAgent.ProjectName := 'default';

    if not AAgent.LoadProjectData(AAgent.ProjectName, ARestoreActiveChat) then
    begin
      AAgent.ProjectName := 'default';

      if not AAgent.LoadProjectData(AAgent.ProjectName, ARestoreActiveChat) then
        AAgent.SaveProjectData;
    end;

    Result := True;
  finally
    Root.Free;
  end;
end;

function LoadTermSettings(ATermManager: TCustomTermManager): boolean;
var
  Root: TJSONObject;
  Data: TJSONObject;
  V: TJSONData;
  I: integer;
begin
  Result := False;
  if not Assigned(ATermManager) or not ATermManager.SaveConfig then
    Exit(True);

  if not FindSection(ATermManager.AppName, 'TermManager', Root, Data) then
  begin
    Root.Free;
    Exit(True);
  end;

  try
    ATermManager.Path := ReadString(Data, 'Path', ATermManager.Path);
    ATermManager.Language := ReadString(Data, 'Language', ATermManager.Language);
    ATermManager.KeepScrollPosition := ReadBoolean(Data, 'KeepScrollPosition', ATermManager.KeepScrollPosition);
    ATermManager.EscDelay := ReadInteger(Data, 'EscDelay', ATermManager.EscDelay);
    ATermManager.ShowThinking := ReadBoolean(Data, 'ShowThinking', ATermManager.ShowThinking);
    ATermManager.ShowAgentStats := ReadBoolean(Data, 'ShowAgentStats', ATermManager.ShowAgentStats);
    ATermManager.ShowToolOutput := ReadBoolean(Data, 'ShowToolOutput', ATermManager.ShowToolOutput);
    ATermManager.ShowToolRead := ReadBoolean(Data, 'ShowToolRead', ATermManager.ShowToolRead);
    ATermManager.ShowToolWrite := ReadBoolean(Data, 'ShowToolWrite', ATermManager.ShowToolWrite);
    ATermManager.PreviewReadLimit := ReadInteger(Data, 'PreviewReadLimit', ATermManager.PreviewReadLimit);
    ATermManager.ShellExec := ReadString(Data, 'ShellExec', ATermManager.ShellExec);
    ATermManager.CommandTimeout := ReadInteger(Data, 'CommandTimeout', ATermManager.CommandTimeout);
    ATermManager.AgentStatsFormat := ReadString(Data, 'AgentStatsFormat', ATermManager.AgentStatsFormat);
    ATermManager.Prompt := ReadString(Data, 'Prompt', ATermManager.Prompt);
    ATermManager.ThinkingLabel := ReadString(Data, 'ThinkingLabel', ATermManager.ThinkingLabel);
    ATermManager.ToolCall := ReadString(Data, 'ToolCall', ATermManager.ToolCall);

    V := Data.Find('CursorStyle');
    if V <> nil then
    begin
      I := GetEnumValue(TypeInfo(TTermCursorStyle), V.AsString);
      if I >= 0 then
        ATermManager.CursorStyle := TTermCursorStyle(I);
    end;

    V := Data.Find('Colors');
    if (V <> nil) and (V.JSONType = jtObject) then
      LoadTermColors(TJSONObject(V), ATermManager);

    Result := True;
  finally
    Root.Free;
  end;
end;

function SaveSettings(AManager: TCustomOllamaManager; AAgent: TCustomOllamaAgent; ATermManager: TCustomTermManager): boolean;
var
  AppName: string;
begin
  Result := False;
  AppName := string.Empty;

  if Assigned(AManager) and AManager.SaveConfig then
    AppName := AManager.AppName;

  if Assigned(AAgent) and AAgent.SaveConfig then
  begin
    if (AppName <> string.Empty) and (AppName <> AAgent.AppName) then
      Exit;
    AppName := AAgent.AppName;
  end;

  if Assigned(ATermManager) and ATermManager.SaveConfig then
  begin
    if (AppName <> string.Empty) and (AppName <> ATermManager.AppName) then
      Exit;
    AppName := ATermManager.AppName;
  end;

  if AppName = string.Empty then
    Exit(True);

  Result := SaveManagerSettings(AManager) and SaveAgentSettings(AAgent) and SaveTermSettings(ATermManager);
end;

function LoadSettings(AManager: TCustomOllamaManager; AAgent: TCustomOllamaAgent; ATermManager: TCustomTermManager;
  out FirstRun: boolean; ARestoreActiveChat: boolean = False): boolean;
var
  AppName: string;
  FileName: string;
begin
  Result := False;
  FirstRun := False;
  AppName := string.Empty;

  if Assigned(AManager) and AManager.SaveConfig then
    AppName := AManager.AppName;

  if Assigned(AAgent) and AAgent.SaveConfig then
  begin
    if (AppName <> string.Empty) and (AppName <> AAgent.AppName) then
      Exit;
    AppName := AAgent.AppName;
  end;

  if Assigned(ATermManager) and ATermManager.SaveConfig then
  begin
    if (AppName <> string.Empty) and (AppName <> ATermManager.AppName) then
      Exit;
    AppName := ATermManager.AppName;
  end;

  if AppName = string.Empty then
    Exit(True);

  FileName := GetSettingsFileName(AppName);
  FirstRun := not FileExists(FileName);

  if Assigned(AManager) then
    AManager.BeginSettingsUpdate;
  if Assigned(AAgent) then
    AAgent.BeginSettingsUpdate;
  if Assigned(ATermManager) then
    ATermManager.BeginSettingsUpdate;

  try
    Result := LoadManagerSettings(AManager) and LoadAgentSettings(AAgent, ARestoreActiveChat) and LoadTermSettings(ATermManager);
  finally
    if Assigned(ATermManager) then
      ATermManager.EndSettingsUpdate;
    if Assigned(AAgent) then
      AAgent.EndSettingsUpdate;
    if Assigned(AManager) then
      AManager.EndSettingsUpdate;
  end;
end;

end.
