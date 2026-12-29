//-----------------------------------------------------------------------------------
//  OllamaKit Package © 2026 by Alexander Tverskoy
//  Licensed under the MIT License
//  You may obtain a copy of the License at https://opensource.org/licenses/MIT
//-----------------------------------------------------------------------------------

unit OllamaUtils;

{$mode objfpc}{$H+}

interface

uses
  {$IFDEF WINDOWS}
  Windows,
  {$ENDIF}
  Masks,
  Classes,
  SysUtils,
  fpjson;

type
  { Agent execution modes }
  TAgentMode = (
    amTalk,
    amTask,
    amPlan,
    amInterview
    );

  { Strategies for handling an exhausted context window }
  TAgentContextStrategy = (
    acsContinue,
    acsSummarize
    );

  { Model thinking modes supported by the Ollama API }
  TOllamaThinkMode = (
    otmDefault,
    otmOn,
    otmOff,
    otmLow,
    otmMedium,
    otmHigh
    );

  { Error kind reported by TOllamaErrorEvent }
  TOllamaErrorKind = (
    oekNone,          // no error
    oekUnknown,       // unknown error
    oekConnection,    // connection or socket failure
    oekTimeout,       // request timed out
    oekHttpClient,    // HTTP 4xx
    oekHttpServer,    // HTTP 5xx
    oekJson,          // invalid JSON response
    oekNotFound,      // resource (model) not found (HTTP 404)
    oekCancelled      // operation cancelled
    );

  { Toggleable sections of the popup menu }
  TOllamaMenuSection = (msPull, msKeepAlive, msServer, msModels, msConnect);
  TOllamaMenuSections = set of TOllamaMenuSection;

  { Background operation kinds }
  TOllamaBgOp = (boPull, boStart, boStop, boRefresh, boTest);

  { Feature toggles controlled by the Features set property }
  TAgentFeature = (
    // Enable built-in file tools
    afFileTools,
    // Enable shell command execution
    afExecCommand,
    // Enable Git operations
    afGit,
    // Enable interactive user questions
    afInteractive,
    // Enable explicit task completion
    afFinish,
    // Enable web access
    afWebTools,
    // Enable plan management
    afPlanning,
    // Enable Agent Skills management and loading
    afSkills
    );
  TAgentFeatures = set of TAgentFeature;

  { Kinds of tools }
  TAgentToolKind = (
    atkListFiles, atkGlob, atkGrep, atkReadAgentsMd, atkOpenFile,
    atkReadFilePreview, atkReadFileLines, atkReadFile, atkFileInfo,
    atkApplyPatch, atkWriteFile, atkEditFile, atkInsertCode,
    atkReplaceRange, atkDeleteFile, atkMoveFile, atkCopyFile,
    atkCreateDirectory, atkExecCommand, atkGitStatus, atkGitDiff,
    atkGitLog, atkGitCommit, atkAskUser, atkFinish, atkWebFetch,
    atkWebSearch, atkUser,
    atkSubmitPlan, atkUpdatePlan, atkCompleteStep,
    atkSuggestInput,
    atkSkillSearch, atkSkillFetch, atkLoadSkill
    );

  { Terminal cursor }
  TTermCursorStyle = (
    tcsDefault,
    tcsBlinkingBlock,
    tcsSteadyBlock,
    tcsBlinkingUnderline,
    tcsSteadyUnderline,
    tcsBlinkingBar,
    tcsSteadyBar,
    tcsThickUnderline
    );

  { Stores the boundaries of one terminal operation }
  TTerminalOutputMark = record
    OutputStart: SizeInt;
    InputKind: integer;
    ShellLogCount: integer;
    ScreenRow: integer;
    ScreenCol: integer;
  end;
  TTerminalOutputMarks = array of TTerminalOutputMark;

  { Buffer type for piping output with zero-initialization }
  TProcessBuffer = array[0..4095] of byte;

  { Operation kind passed to OnRoute before each action }
  TAgentOperation = (aoChat, aoToolCall);

  { Terminal reason reported by OnFinish }
  TAgentFinishReason = (afrSuccess, afrMaxSteps, afrCancelled, afrError, afrModelNotSet);

  { Statistics collected during one agent run }
  TAgentRunStats = record
    TotalMs: QWord;
    ToolCount: integer;
    ToolMs: QWord;
    ThinkingCount: integer;
    ThinkingMs: QWord;
    AnswerCount: integer;
    AnswerMs: QWord;
    PromptTokens: QWord;
    EvalTokens: QWord;
    CachedTokens: QWord;
    PromptEvalTokens: QWord;
    PromptMs: QWord;
    EvalMs: QWord;
    ModelMs: QWord;
    LoadMs: QWord;
  end;

  { Encoding selector for ReadTextFileSafe }
  TFileEncoding = (feAuto, feUTF8, feANSI, feUTF16LE, feUTF16BE);

  { Shell family detected from the executable name }
  TShellFamily = (sfUnknown, sfCmd, sfPowerShell, sfUnix);

  { Classification of a single input line }
  TTermInputKind = (tikEmpty, tikBuiltin, tikCommand, tikAgent);

  { Standard 16-color Windows console palette }
  TConsoleColor = (
    // Standard colors, 0 to 7
    ccBlack, ccRed, ccGreen, ccYellow, ccBlue, ccMagenta, ccCyan, ccLightGray,
    // Bright colors, 8 to 15
    ccDarkGray, ccLightRed, ccLightGreen, ccLightYellow, ccLightBlue,
    ccLightMagenta, ccLightCyan, ccWhite
    );

  { Semantic color roles used by terminal output }
  TTermColor = (tcDefault, tcDim, tcWelcome, tcThinkingBadge, tcToolBadge, tcToolReadOp, tcToolWriteOp,
    tcErrorBadge, tcWarnBadge, tcPromptInput, tcLog, tcMarkdownMarker, tcMarkdownBold, tcMarkdownItalic,
    tcMarkdownStrike, tcMarkdownCode, tcMarkdownFencedCode, tcMarkdownHighlight, tcMarkdownHeading,
    tcMarkdownQuote, tcMarkdownList, tcMarkdownLinkText, tcMarkdownLinkUrl,
    tcAgentDone, tcPlanBadge, tcPlanText, tcPlanCompleted,
    tcPreviewAdded, tcPreviewRemoved, tcPreviewLineNumber, tcPreviewAddedMarker, tcPreviewRemovedMarker,
    tcPreviewText, tcToolKey, tcToolValue, tcToolString, tcToolContent);

{$IFDEF WINDOWS}

// Maps palette color to Windows foreground attribute bits
function ColorToAttr(AColor: TConsoleColor): word;

// Applies console text attribute directly, ignored for redirected handles
procedure SetConsoleColor(AAttr: word);

// Clears pending cancellation key states before starting a monitored operation
procedure ClearCancelKeyState;

// Writes UTF-8 bytes directly to handle bypassing codepage conversion
procedure WriteUtf8ToHandle(AHandle: THandle; const ABytes: rawbytestring);

// Writes text to stdout as UTF-8, bypassing Output codepage
procedure ConWriteUtf8(const AText: string);

// Hides console cursor, used to suppress flicker during redraw
procedure HideConsoleCursor;

// Restores console cursor visibility, used after redraw
procedure ShowConsoleCursor;

// Sets the console cursor position
procedure ConGotoXY(X, Y: integer);

// Returns the current console cursor row
function ConWhereY: integer;

// Clears the console line from the current cursor position to the end
procedure ConClearLineFromCursor;

// Clears the entire console screen and resets the cursor position
procedure ClearScreen;

{$ELSE}

procedure ConGotoXY(X, Y: integer);

function ConWhereY: integer;

procedure ConClearLineFromCursor;

procedure ClearScreen;

{$ENDIF}

// Classifies an HTTP status code into the corresponding error kind
function ClassifyHttp(const Code: integer): TOllamaErrorKind;

// Checks whether a Unicode code point represents an emoji
function IsEmojiCodePoint(const ACode: cardinal): boolean;

// Removes emoji and symbol ranges that plain console fonts cannot render
function StripEmojiChars(const AText: string): string;

// Converts a color name to a console color value
function TryParseTermColor(const AValue: string; out AColor: TConsoleColor): boolean;

// Converts a console palette value to its short name
function TermColorName(AColor: TConsoleColor): string;

// Detect pause commands in a batch script
function HasPauseCommand(const AText: string): boolean;

// Detect the shell family by executable name
function DetectShellFamily(const AShell: string): TShellFamily;

// Encode a PowerShell command as Base64 UTF-16LE
function EncodePowerShellCommand(const ACommand: string): string;

// Converts interactive cmd FOR variables to batch-file syntax
function PrepareCmdBatchScript(const ACommand: string): string;

// Creates a temporary batch file and a file for the resulting working directory
procedure CreateCmdBatchScript(const ACommand: string; out ATempFileName, AScriptFileName, ACwdFileName: string);

// Creates a temporary PowerShell script and a file for the resulting working directory
procedure CreatePowerShellScript(const ACommand: string; out ATempFileName, AScriptFileName, ACwdFileName: string);

// Reads a small text file used to retrieve the working directory after script execution
function ReadAgentSmallTextFile(const APath: string): string;

// Returns display name for an agent operation kind
function AgentOpName(AOp: TAgentOperation): string;

// Returns display name for a finish reason
function AgentFinishReasonName(AReason: TAgentFinishReason): string;

// Returns True when the named tool is read-only and safe to run concurrently
function IsParallelSafeTool(const AName: string): boolean;

// Resolves common aliases to built-in agent tool names
function NormalizeAgentToolName(const AName: string): string;

// Strict UTF-8 byte validation used by feAuto detection
function TryDecodeUTF8Strict(const ARaw: TBytes; out AText: unicodestring): boolean;

// Extracts a line range while preserving the original line separators
function ExtractTextLineRange(const AText: unicodestring; AStartLine, AEndLine: integer; out ATotalLines: integer): unicodestring;

// Reads a text file safely with optional encoding, line range and size limits
function ReadTextFileSafe(const APath: string; out AContent: string; AEncoding: TFileEncoding; AStartLine: integer;
  AEndLine: integer; AMaxBytes: int64; out ATotalLines: integer; out ABytesRead: int64; out AFileSize: int64): boolean;

// Reads a text file safely using the specified encoding
function ReadTextFileSafe(const APath: string; out AContent: string; AEncoding: TFileEncoding): boolean;

// Reads a text file safely using automatic encoding detection
function ReadTextFileSafe(const APath: string; out AContent: string): boolean;

// Writes UTF-8 text to file, creates parent directories
function WriteTextFileSafe(const APath, AContent: string): boolean;

// Parses an IPv4 dotted quad, returns False on malformed input
function ParseIPv4(const AHost: string; out O1, O2, O3, O4: integer): boolean;

// Returns True for localhost names, loopback and unspecified addresses
function IsLocalhostAddress(const AHost: string): boolean;

// Returns True for RFC1918, CGNAT, link-local, multicast and reserved ranges
function IsPrivateAddress(const AHost: string): boolean;

// Validates http or https URL and extracts the host into AHost
function IsSafeHttpUrl(const AUrl: string; out AHost: string): boolean;

// Converts git-style globs like **/*.md and [Aa] classes to Windows patterns
function NormalizeGlobPattern(const APattern: string): string;

// Expands {a,b,c} alternatives into separate patterns, supports nesting
function ExpandBracePatterns(const APattern: string): TStringList;

// Loads simple .gitignore rules from ARootPath, skips comments and negations
function LoadGitignorePatterns(const ARootPath: string): TStringList;

// Returns True when the relative path matches any .gitignore rule
function IsIgnoredByGitignore(const ARelPath: string; APatterns: TStringList): boolean;

// Finds a safe cut point for history compaction, -1 when no valid cut exists
function FindCompactionCutPoint(AMessages: TJSONArray; AKeepLast: integer; AExcludeCurrentRun: boolean = False): integer;

// Builds a message JSON without internal service data
function BuildContextMessageJson(AData: TJSONData; AIncludeThinking: boolean = False): string;

// Build the request messages JSON array, filtering out empty messages.
function BuildRequestMessagesJson(AMessages: TJSONArray): string;

// Truncates older tool results while preserving the most recent ones
procedure TruncateOldToolResults(AMessages: TJSONArray; AKeepRecent, AMaxBytes: integer);

// Keeps system messages, user messages and final assistant answers
procedure FilterHistoryToChat(AMessages: TJSONArray);

// Reads an integer argument, accepting number or string forms like "102400.0"
function GetIntArg(AArgs: TJSONObject; const AName: string; ADefault: int64): int64;

// Reads a boolean argument, accepting bool, number or string forms
function GetBoolArg(AArgs: TJSONObject; const AName: string; ADefault: boolean): boolean;

// Returns True for build artifacts and VCS metadata that clutter file listings
function IsJunkFileForFind(const ARelPath: string): boolean;

// Returns True when the pattern contains regex syntax that almost never
// appears in a literal search term (anchors, word classes, alternation)
function PatternLooksLikeRegex(const APattern: string): boolean;

// Returns True for well-known secret files that should not be exposed to the LLM
function IsSensitiveFile(const AFullPath: string): boolean;

// Converts JSON history data into a native JSON value
function HistoryToJSONData(const AHistory: string): TJSONData;

// Converts chat history between JSON strings and JSON data
function HistoryFromJSON(AData: TJSONData): string;

// Returns True when terminal output contains visible text
function TerminalOutputHasText(const AText: string): boolean;

// Converts an agent mode to its string representation
function AgentModeToString(AMode: TAgentMode): string;

// Parses an agent mode from its string representation
function TryStrToAgentMode(const AValue: string; out AMode: TAgentMode): boolean;

// Returns the next agent mode in the switching cycle
function NextAgentMode(AMode: TAgentMode): TAgentMode;

// Builds a progress bar using completed and remaining blocks
function BuildProgressBar(ACompleted, ATotal: integer; ABrackets: boolean = False): string;

// Converts a context strategy to its string representation
function ContextStrategyToString(AStrategy: TAgentContextStrategy): string;

// Parses a context strategy from its string representation
function TryStrToContextStrategy(const AValue: string; out AStrategy: TAgentContextStrategy): boolean;

// Format token counts as rounded K values
function FormatTokenCountK(AValue: int64): string;

implementation

uses OllamaConsts;

{$IFDEF WINDOWS}

function ColorToAttr(AColor: TConsoleColor): word;
const
  MAP: array[TConsoleColor] of word = (
    // Standard colors, 0 to 7
    0,                                                     // ccBlack
    FOREGROUND_RED,                                        // ccRed
    FOREGROUND_GREEN,                                      // ccGreen
    FOREGROUND_RED or FOREGROUND_GREEN,                    // ccYellow
    FOREGROUND_BLUE,                                       // ccBlue
    FOREGROUND_RED or FOREGROUND_BLUE,                     // ccMagenta
    FOREGROUND_GREEN or FOREGROUND_BLUE,                   // ccCyan
    FOREGROUND_RED or FOREGROUND_GREEN or FOREGROUND_BLUE, // ccLightGray
    // Bright colors, 8 to 15
    FOREGROUND_INTENSITY,                                  // ccDarkGray
    FOREGROUND_RED or FOREGROUND_INTENSITY,                // ccLightRed
    FOREGROUND_GREEN or FOREGROUND_INTENSITY,              // ccLightGreen
    FOREGROUND_RED or FOREGROUND_GREEN or FOREGROUND_INTENSITY, // ccLightYellow
    FOREGROUND_BLUE or FOREGROUND_INTENSITY,               // ccLightBlue
    FOREGROUND_RED or FOREGROUND_BLUE or FOREGROUND_INTENSITY, // ccLightMagenta
    FOREGROUND_GREEN or FOREGROUND_BLUE or FOREGROUND_INTENSITY, // ccLightCyan
    FOREGROUND_RED or FOREGROUND_GREEN or FOREGROUND_BLUE or FOREGROUND_INTENSITY // ccWhite
    );
begin
  Result := MAP[AColor];
end;

procedure SetConsoleColor(AAttr: word);
var
  Handle: THandle;
begin
  Handle := GetStdHandle(STD_OUTPUT_HANDLE);
  SetConsoleTextAttribute(Handle, AAttr);
end;

procedure ClearCancelKeyState;
begin
  GetAsyncKeyState(VK_ESCAPE);
  GetAsyncKeyState(Ord('C'));
  GetAsyncKeyState(VK_LCONTROL);
  GetAsyncKeyState(VK_RCONTROL);
end;

procedure WriteUtf8ToHandle(AHandle: THandle; const ABytes: rawbytestring);
const
  ENABLE_VIRTUAL_TERMINAL_PROCESSING = $0004;
var
  Mode: DWORD;
  Written: DWORD;
  Wide: unicodestring;
  Ok: boolean;
begin
  if Length(ABytes) = 0 then
    Exit;

  Mode := 0;
  Written := 0;
  Ok := False;

  if (AHandle <> INVALID_HANDLE_VALUE) and GetConsoleMode(AHandle, Mode) then
  begin
    // Enable ANSI escape sequence processing when supported
    if (Mode and ENABLE_VIRTUAL_TERMINAL_PROCESSING) = 0 then
      SetConsoleMode(AHandle, Mode or ENABLE_VIRTUAL_TERMINAL_PROCESSING);

    Wide := UTF8Decode(ABytes);
    if Length(Wide) > 0 then
      Ok := WriteConsoleW(AHandle, pwidechar(Wide), Length(Wide), Written, nil);
  end;

  // Fallback when WriteConsoleW fails or handle is not a console
  if not Ok then
    WriteFile(AHandle, ABytes[1], Length(ABytes), Written, nil);
end;

procedure ConWriteUtf8(const AText: string);
begin
  WriteUtf8ToHandle(GetStdHandle(STD_OUTPUT_HANDLE), UTF8Encode(AText));
end;

procedure HideConsoleCursor;
begin
  ConWriteUtf8(#27'[?25l');
end;

procedure ShowConsoleCursor;
begin
  ConWriteUtf8(#27'[?25h');
end;

procedure ConGotoXY(X, Y: integer);
var
  Coord: TCoord;
begin
  Coord.X := X - 1;
  Coord.Y := Y - 1;
  SetConsoleCursorPosition(GetStdHandle(STD_OUTPUT_HANDLE), Coord);
end;

function ConWhereY: integer;
var
  Info: TConsoleScreenBufferInfo;
begin
  Result := 1;
  Info := Default(TConsoleScreenBufferInfo);
  if GetConsoleScreenBufferInfo(GetStdHandle(STD_OUTPUT_HANDLE), Info) then
    Result := Info.dwCursorPosition.Y + 1;
end;

procedure ConClearLineFromCursor;
var
  Info: TConsoleScreenBufferInfo;
  Count: DWORD;
  Written: DWORD;
begin
  Written := 0;
  Info := Default(TConsoleScreenBufferInfo);
  if GetConsoleScreenBufferInfo(GetStdHandle(STD_OUTPUT_HANDLE), Info) then
  begin
    Count := Info.dwSize.X - Info.dwCursorPosition.X;
    if Count > 0 then
    begin
      FillConsoleOutputCharacter(GetStdHandle(STD_OUTPUT_HANDLE), ' ', Count,
        Info.dwCursorPosition, Written);
      FillConsoleOutputAttribute(GetStdHandle(STD_OUTPUT_HANDLE), Info.wAttributes,
        Count, Info.dwCursorPosition, Written);
    end;
  end;
end;

procedure ClearScreen;
var
  Info: TConsoleScreenBufferInfo;
  Coord: TCoord;
  Size: DWORD;
  Written: DWORD;
begin
  Written := 0;
  Info := Default(TConsoleScreenBufferInfo);
  if GetConsoleScreenBufferInfo(GetStdHandle(STD_OUTPUT_HANDLE), Info) then
  begin
    Coord.X := 0;
    Coord.Y := 0;
    Size := Info.dwSize.X * Info.dwSize.Y;
    FillConsoleOutputCharacter(GetStdHandle(STD_OUTPUT_HANDLE), ' ', Size,
      Coord, Written);
    FillConsoleOutputAttribute(GetStdHandle(STD_OUTPUT_HANDLE), Info.wAttributes,
      Size, Coord, Written);
    SetConsoleCursorPosition(GetStdHandle(STD_OUTPUT_HANDLE), Coord);
  end;
end;

{$ELSE}

procedure ConGotoXY(X, Y: integer);
begin
  Write(Format(#27'[%d;%dH', [Y, X]));
end;

function ConWhereY: integer;
begin
  Result := 1;
end;

procedure ConClearLineFromCursor;
begin
  Write(#27'[K');
end;

procedure ClearScreen;
begin
  Write(#27'[2J'#27'[H');
end;

{$ENDIF}

function ClassifyHttp(const Code: integer): TOllamaErrorKind;
begin
  if Code = 404 then
    Result := oekNotFound
  else if (Code >= 400) and (Code < 500) then
    Result := oekHttpClient
  else if (Code >= 500) and (Code < 600) then
    Result := oekHttpServer
  else
    Result := oekUnknown;
end;

function IsEmojiCodePoint(const ACode: cardinal): boolean;
begin
  Result :=
    // Emoticons, pictographs, transport and supplemental symbols
    ((ACode >= $1F000) and (ACode <= $1FAFF)) or ((ACode >= $1FC00) and (ACode <= $1FFFD)) or

    // Regional indicator symbols used by flags
    ((ACode >= $1F1E6) and (ACode <= $1F1FF)) or

    // Emoji presentation symbols in the miscellaneous symbol blocks
    (((ACode >= $231A) and (ACode <= $231B)) or ((ACode >= $23E9) and (ACode <= $23EC)) or (ACode = $23F0) or
    (ACode = $23F3) or ((ACode >= $25FD) and (ACode <= $25FE)) or ((ACode >= $2614) and (ACode <= $2615)) or
    ((ACode >= $2648) and (ACode <= $2653)) or (ACode = $267F) or (ACode = $2693) or (ACode = $26A1) or
    ((ACode >= $26AA) and (ACode <= $26AB)) or ((ACode >= $26BD) and (ACode <= $26BE)) or
    ((ACode >= $26C4) and (ACode <= $26C5)) or (ACode = $26CE) or (ACode = $26D4) or (ACode = $26EA) or
    ((ACode >= $26F2) and (ACode <= $26F3)) or (ACode = $26F5) or (ACode = $26FA) or (ACode = $26FD) or
    (ACode = $2705) or ((ACode >= $270A) and (ACode <= $270B)) or (ACode = $2728) or (ACode = $274C) or
    (ACode = $274E) or ((ACode >= $2753) and (ACode <= $2755)) or (ACode = $2757) or ((ACode >= $2795) and (ACode <= $2797)) or
    (ACode = $27B0) or (ACode = $27BF) or ((ACode >= $2B1B) and (ACode <= $2B1C)) or (ACode = $2B50) or (ACode = $2B55));
end;

function StripEmojiChars(const AText: string): string;
var
  Wide, Filtered: unicodestring;
  I, J: integer;
  Code: cardinal;
begin
  Wide := UTF8Decode(AText);
  Filtered := '';
  SetLength(Filtered, Length(Wide));
  I := 1;
  J := 0;

  while I <= Length(Wide) do
  begin
    Code := Ord(Wide[I]);

    // Decode UTF-16 surrogate pairs into a Unicode code point
    if (Code >= $D800) and (Code <= $DBFF) and (I < Length(Wide)) and (Ord(Wide[I + 1]) >= $DC00) and (Ord(Wide[I + 1]) <= $DFFF) then
    begin
      Code := $10000 + ((Code - $D800) shl 10) + (Ord(Wide[I + 1]) - $DC00);

      if not IsEmojiCodePoint(Code) then
      begin
        Inc(J);
        Filtered[J] := Wide[I];
        Inc(J);
        Filtered[J] := Wide[I + 1];
      end;

      Inc(I, 2);
      Continue;
    end;

    // Remove emoji variation selector and keycap combining mark
    if (Code = $FE0F) or (Code = $20E3) then
    begin
      Inc(I);
      Continue;
    end;

    if not IsEmojiCodePoint(Code) then
    begin
      Inc(J);
      Filtered[J] := Wide[I];
    end;

    Inc(I);
  end;

  SetLength(Filtered, J);
  Result := UTF8Encode(Filtered);
end;

function TryParseTermColor(const AValue: string; out AColor: TConsoleColor): boolean;
begin
  Result := True;
  case LowerCase(Trim(AValue)) of
    'black': AColor := ccBlack;
    'red': AColor := ccRed;
    'green': AColor := ccGreen;
    'yellow': AColor := ccYellow;
    'blue': AColor := ccBlue;
    'magenta': AColor := ccMagenta;
    'cyan': AColor := ccCyan;
    'gray', 'lightgray': AColor := ccLightGray;
    'darkgray': AColor := ccDarkGray;
    'lightred': AColor := ccLightRed;
    'lightgreen': AColor := ccLightGreen;
    'lightyellow': AColor := ccLightYellow;
    'lightblue': AColor := ccLightBlue;
    'lightmagenta': AColor := ccLightMagenta;
    'lightcyan': AColor := ccLightCyan;
    'white': AColor := ccWhite;
    else
      Result := False;
  end;
end;

function TermColorName(AColor: TConsoleColor): string;
begin
  case AColor of
    ccBlack: Result := 'black';
    ccRed: Result := 'red';
    ccGreen: Result := 'green';
    ccYellow: Result := 'yellow';
    ccBlue: Result := 'blue';
    ccMagenta: Result := 'magenta';
    ccCyan: Result := 'cyan';
    ccLightGray: Result := 'gray';
    ccDarkGray: Result := 'darkgray';
    ccLightRed: Result := 'lightred';
    ccLightGreen: Result := 'lightgreen';
    ccLightYellow: Result := 'lightyellow';
    ccLightBlue: Result := 'lightblue';
    ccLightMagenta: Result := 'lightmagenta';
    ccLightCyan: Result := 'lightcyan';
    ccWhite: Result := 'white';
    else
      ;
  end;
end;

function HasPauseCommand(const AText: string): boolean;
var
  Lines: TStringList;
  I, P: integer;
  S, Token: string;
begin
  Result := False;
  Lines := TStringList.Create;
  try
    Lines.Text := StringReplace(AText, #13#10, #10, [rfReplaceAll]);

    for I := 0 to Lines.Count - 1 do
    begin
      S := TrimLeft(Lines[I]);

      // Skip command echo prefixes
      while (S <> string.Empty) and (S[1] = '@') do
        Delete(S, 1, 1);

      S := TrimLeft(S);
      if S = string.Empty then
        Continue;

      P := 1;
      while (P <= Length(S)) and not (S[P] in [' ', #9, '>', '<', '|', '&']) do
        Inc(P);

      Token := LowerCase(Copy(S, 1, P - 1));

      if Token = 'pause' then
        Exit(True);
    end;
  finally
    Lines.Free;
  end;
end;

function DetectShellFamily(const AShell: string): TShellFamily;
var
  S: string;
begin
  S := LowerCase(ExtractFileName(Trim(AShell)));

  if (S = 'cmd.exe') or (S = 'cmd') or (S = 'command.com') then
    Exit(sfCmd);

  if (S = 'powershell.exe') or (S = 'powershell') or (S = 'pwsh.exe') or (S = 'pwsh') then
    Exit(sfPowerShell);

  if (S = 'sh') or (S = 'sh.exe') or (S = 'bash') or (S = 'bash.exe') or (S = 'zsh') or (S = 'zsh.exe') or
    (S = 'dash') or (S = 'fish') or (S = 'ksh') then
    Exit(sfUnix);

  Result := sfUnknown;
end;

function EncodePowerShellCommand(const ACommand: string): string;
const
  Base64Chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
var
  UnicodeText: unicodestring = '';
  Data: rawbytestring = '';
  I, J: integer;
  B0, B1, B2: byte;
begin
  UnicodeText := UTF8Decode(ACommand);
  SetLength(Data, Length(UnicodeText) * 2);

  // Convert UTF-16 code units to little-endian bytes
  for I := 1 to Length(UnicodeText) do
  begin
    Data[(I - 1) * 2 + 1] := ansichar(Ord(UnicodeText[I]) and $FF);
    Data[(I - 1) * 2 + 2] := ansichar((Ord(UnicodeText[I]) shr 8) and $FF);
  end;

  Result := string.Empty;
  I := 1;

  // Encode the UTF-16LE data as Base64
  while I <= Length(Data) do
  begin
    B0 := Ord(Data[I]);
    B1 := 0;
    B2 := 0;

    if I + 1 <= Length(Data) then
      B1 := Ord(Data[I + 1]);
    if I + 2 <= Length(Data) then
      B2 := Ord(Data[I + 2]);

    J := Length(Result);
    SetLength(Result, J + 4);

    Result[J + 1] := Base64Chars[(B0 shr 2) + 1];
    Result[J + 2] := Base64Chars[(((B0 and 3) shl 4) or (B1 shr 4)) + 1];

    if I + 1 <= Length(Data) then
      Result[J + 3] := Base64Chars[(((B1 and 15) shl 2) or (B2 shr 6)) + 1]
    else
      Result[J + 3] := '=';

    if I + 2 <= Length(Data) then
      Result[J + 4] := Base64Chars[(B2 and 63) + 1]
    else
      Result[J + 4] := '=';

    Inc(I, 3);
  end;
end;

function PrepareCmdBatchScript(const ACommand: string): string;
var
  I: integer;
begin
  Result := string.Empty;
  I := 1;

  while I <= Length(ACommand) do
  begin
    if (ACommand[I] = '%') and ((I = 1) or (ACommand[I - 1] <> '%')) and (I < Length(ACommand)) and
      (ACommand[I + 1] in ['A'..'Z', 'a'..'z']) and ((I + 2 > Length(ACommand)) or not (ACommand[I + 2] in
      ['A'..'Z', 'a'..'z', '0'..'9', '_', '%'])) then
    begin
      Result := Result + '%%' + ACommand[I + 1];
      Inc(I, 2);
      Continue;
    end
    else
      Result := Result + ACommand[I];

    Inc(I);
  end;
end;

procedure CreateCmdBatchScript(const ACommand: string; out ATempFileName, AScriptFileName, ACwdFileName: string);
var
  ScriptData: rawbytestring;
  ScriptStream: TFileStream;
begin
  ATempFileName := SysUtils.GetTempFileName;
  AScriptFileName := ChangeFileExt(ATempFileName, '.cmd');
  ACwdFileName := SysUtils.GetTempFileName;

  // Create the temporary files before renaming or using them
  ScriptStream := TFileStream.Create(ATempFileName, fmCreate);
  ScriptStream.Free;

  ScriptStream := TFileStream.Create(ACwdFileName, fmCreate);
  ScriptStream.Free;

  if not RenameFile(ATempFileName, AScriptFileName) then
    raise Exception.Create(rsOllamaUtils_CannotCreateBatchFile);

  // Append the final working directory to a separate file
  ScriptData := rawbytestring(PrepareCmdBatchScript(ACommand) + LineEnding + '@echo %CD%> "' + ACwdFileName + '"' + LineEnding);

  ScriptStream := TFileStream.Create(AScriptFileName, fmCreate);
  try
    if Length(ScriptData) > 0 then
      ScriptStream.WriteBuffer(ScriptData[1], Length(ScriptData));
  finally
    ScriptStream.Free;
  end;
end;

procedure CreatePowerShellScript(const ACommand: string; out ATempFileName, AScriptFileName, ACwdFileName: string);
var
  ScriptData: rawbytestring;
  ScriptStream: TFileStream;
begin
  ATempFileName := SysUtils.GetTempFileName;
  AScriptFileName := ChangeFileExt(ATempFileName, '.ps1');
  ACwdFileName := SysUtils.GetTempFileName;

  // Create the temporary files before renaming or using them
  ScriptStream := TFileStream.Create(ATempFileName, fmCreate);
  ScriptStream.Free;

  ScriptStream := TFileStream.Create(ACwdFileName, fmCreate);
  ScriptStream.Free;

  if not RenameFile(ATempFileName, AScriptFileName) then
    raise Exception.Create(rsOllamaUtils_CannotCreatePsScript);

  // Configure UTF-8 output and save the final working directory
  ScriptData := UTF8Encode(UTF8Decode('$ProgressPreference = ''SilentlyContinue''' + LineEnding +
    '$utf8 = New-Object System.Text.UTF8Encoding -ArgumentList $false' + LineEnding + '[Console]::OutputEncoding = $utf8' +
    LineEnding + '$OutputEncoding = $utf8' + LineEnding + ACommand + LineEnding + '[IO.File]::WriteAllText(''' +
    StringReplace(ACwdFileName, '''', '''''', [rfReplaceAll]) + ''', (Get-Location).Path, $utf8)' + LineEnding));

  ScriptStream := TFileStream.Create(AScriptFileName, fmCreate);
  try
    // Write UTF-8 BOM for Windows PowerShell 5.1
    ScriptStream.WriteByte($EF);
    ScriptStream.WriteByte($BB);
    ScriptStream.WriteByte($BF);

    if Length(ScriptData) > 0 then
      ScriptStream.WriteBuffer(ScriptData[1], Length(ScriptData));
  finally
    ScriptStream.Free;
  end;
end;

function ReadAgentSmallTextFile(const APath: string): string;
var
  Stream: TFileStream;
  Buf: rawbytestring;
  ReadCount: int64;
begin
  Result := string.Empty;
  Buf := string.Empty;

  if not FileExists(APath) then
    Exit;

  Stream := TFileStream.Create(APath, fmOpenRead or fmShareDenyNone);
  try
    SetLength(Buf, Stream.Size);
    if Length(Buf) > 0 then
    begin
      ReadCount := Stream.Read(Buf[1], Length(Buf));
      SetLength(Buf, ReadCount);
      Result := string(UTF8Decode(Buf));
    end;
  finally
    Stream.Free;
  end;
end;

function AgentOpName(AOp: TAgentOperation): string;
begin
  case AOp of
    aoChat: Result := 'Chat';
    aoToolCall: Result := 'ToolCall';
    else
      Result := 'Unknown';
  end;
end;

function AgentFinishReasonName(AReason: TAgentFinishReason): string;
begin
  case AReason of
    afrSuccess: Result := 'Success';
    afrMaxSteps: Result := 'MaxSteps';
    afrCancelled: Result := 'Cancelled';
    afrError: Result := 'Error';
    afrModelNotSet: Result := 'ModelNotSet';
    else
      Result := 'Unknown';
  end;
end;

function IsParallelSafeTool(const AName: string): boolean;
begin
  Result := (AName = 'open_file') or (AName = 'list_files') or (AName = 'glob') or (AName = 'grep') or
    (AName = 'file_info') or (AName = 'open_agents_md') or (AName = 'web_fetch') or (AName = 'web_search') or
    (AName = 'skill_search') or (AName = 'load_skill');
end;

function NormalizeAgentToolName(const AName: string): string;
begin
  Result := LowerCase(Trim(AName));

  if (Result = 'search') or (Result = 'search_text') then
    Result := 'grep'
  else if (Result = 'search_files') or (Result = 'find_files') then
    Result := 'glob'
  else if Result = 'ls' then
    Result := 'list_files'
  else if (Result = 'read') or (Result = 'open') then
    Result := 'open_file'
  else if Result = 'write' then
    Result := 'write_file'
  else if Result = 'edit' then
    Result := 'edit_file'
  else if Result = 'delete' then
    Result := 'delete_file'
  else if Result = 'exec_script' then
    Result := 'exec_command';
end;

function TryDecodeUTF8Strict(const ARaw: TBytes; out AText: unicodestring): boolean;
var
  I: integer;
  B1, B2, B3, B4: byte;
begin
  Result := False;
  AText := string.Empty;
  I := 0;

  while I < Length(ARaw) do
  begin
    B1 := ARaw[I];

    if B1 <= $7F then
      Inc(I)
    else if (B1 >= $C2) and (B1 <= $DF) then
    begin
      if I + 1 >= Length(ARaw) then
        Exit;

      B2 := ARaw[I + 1];
      if (B2 < $80) or (B2 > $BF) then
        Exit;

      Inc(I, 2);
    end
    else if (B1 >= $E0) and (B1 <= $EF) then
    begin
      if I + 2 >= Length(ARaw) then
        Exit;

      B2 := ARaw[I + 1];
      B3 := ARaw[I + 2];

      if (B3 < $80) or (B3 > $BF) then
        Exit;

      // Reject overlong encodings and UTF-16 surrogate code points
      if (B1 = $E0) and ((B2 < $A0) or (B2 > $BF)) then
        Exit;
      if (B1 = $ED) and ((B2 < $80) or (B2 > $9F)) then
        Exit;
      if (B1 <> $E0) and (B1 <> $ED) and ((B2 < $80) or (B2 > $BF)) then
        Exit;

      Inc(I, 3);
    end
    else if (B1 >= $F0) and (B1 <= $F4) then
    begin
      if I + 3 >= Length(ARaw) then
        Exit;

      B2 := ARaw[I + 1];
      B3 := ARaw[I + 2];
      B4 := ARaw[I + 3];

      if (B3 < $80) or (B3 > $BF) or (B4 < $80) or (B4 > $BF) then
        Exit;

      // Reject overlong encodings and code points above U+10FFFF
      if (B1 = $F0) and ((B2 < $90) or (B2 > $BF)) then
        Exit;
      if (B1 = $F4) and ((B2 < $80) or (B2 > $8F)) then
        Exit;
      if (B1 <> $F0) and (B1 <> $F4) and ((B2 < $80) or (B2 > $BF)) then
        Exit;

      Inc(I, 4);
    end
    else
      Exit;
  end;

  try
    AText := TEncoding.UTF8.GetString(ARaw);
    Result := True;
  except
    AText := string.Empty;
  end;
end;

function ExtractTextLineRange(const AText: unicodestring; AStartLine, AEndLine: integer; out ATotalLines: integer): unicodestring;
var
  Lines, Breaks: TStringList;
  I: integer;
  BreakText: unicodestring;
begin
  Result := '';
  Lines := TStringList.Create;
  Breaks := TStringList.Create;
  try
    Lines.Text := UTF8Encode(AText);
    ATotalLines := Lines.Count;

    // Collect original line separators, including mixed line endings
    I := 1;
    while I <= Length(AText) do
    begin
      if AText[I] = #13 then
      begin
        if (I < Length(AText)) and (AText[I + 1] = #10) then
        begin
          BreakText := #13#10;
          Inc(I, 2);
        end
        else
        begin
          BreakText := #13;
          Inc(I);
        end;
        Breaks.Add(UTF8Encode(BreakText));
      end
      else if AText[I] = #10 then
      begin
        Breaks.Add(#10);
        Inc(I);
      end
      else
        Inc(I);
    end;

    if AStartLine < 1 then
      AStartLine := 1;

    if (AEndLine < 0) or (AEndLine > ATotalLines) then
      AEndLine := ATotalLines;

    // Reconstruct the requested range using the original separators
    for I := AStartLine to AEndLine do
    begin
      if I > AStartLine then
        Result := Result + UTF8Decode(Breaks[I - 2]);

      Result := Result + UTF8Decode(Lines[I - 1]);
    end;
  finally
    Breaks.Free;
    Lines.Free;
  end;
end;

function ReadTextFileSafe(const APath: string; out AContent: string; AEncoding: TFileEncoding; AStartLine: integer;
  AEndLine: integer; AMaxBytes: int64; out ATotalLines: integer; out ABytesRead: int64; out AFileSize: int64): boolean;
var
  Stream: TFileStream;
  RawBytes, ProbeBytes: TBytes;
  Enc: TEncoding;
  UText, UResult, Probe: unicodestring;
  Lines: TStringList;
  I, RawLength: integer;
  IsUTF8, IsUTF16LE, IsUTF16BE, Truncated, Decoded: boolean;
  CodeUnit: word;
begin
  Result := False;
  AContent := string.Empty;
  ATotalLines := 0;
  ABytesRead := 0;
  AFileSize := 0;
  RawBytes := nil;
  ProbeBytes := nil;
  Enc := nil;
  UText := string.Empty;
  UResult := string.Empty;
  Probe := string.Empty;
  IsUTF8 := False;
  IsUTF16LE := False;
  IsUTF16BE := False;
  Truncated := False;
  Decoded := False;

  if not FileExists(APath) then
    Exit;

  // Read raw bytes from disk, capped by AMaxBytes when set
  try
    Stream := TFileStream.Create(APath, fmOpenRead or fmShareDenyNone);
    try
      AFileSize := Stream.Size;

      if (AMaxBytes > 0) and (AMaxBytes < AFileSize) then
        SetLength(RawBytes, AMaxBytes)
      else
        SetLength(RawBytes, AFileSize);

      if Length(RawBytes) > 0 then
      begin
        Stream.ReadBuffer(RawBytes[0], Length(RawBytes));
        ABytesRead := Length(RawBytes);
      end;

      SetLength(RawBytes, ABytesRead);
      Truncated := AFileSize > ABytesRead;
    finally
      Stream.Free;
    end;
  except
    Exit;
  end;

  // Explicit encoding
  case AEncoding of
    feUTF8:
    begin
      Enc := TEncoding.UTF8;
      IsUTF8 := True;
    end;
    feANSI:
      Enc := TEncoding.ANSI;
    feUTF16LE:
    begin
      Enc := TEncoding.Unicode;
      IsUTF16LE := True;
    end;
    feUTF16BE:
    begin
      Enc := TEncoding.BigEndianUnicode;
      IsUTF16BE := True;
    end;
    else
      ;
  end;

  // BOM detection overrides auto mode
  if (Enc = nil) and (Length(RawBytes) >= 3) and (RawBytes[0] = $EF) and (RawBytes[1] = $BB) and (RawBytes[2] = $BF) then
  begin
    Enc := TEncoding.UTF8;
    IsUTF8 := True;
  end
  else if (Enc = nil) and (Length(RawBytes) >= 2) and (RawBytes[0] = $FF) and (RawBytes[1] = $FE) then
  begin
    Enc := TEncoding.Unicode;
    IsUTF16LE := True;
  end
  else if (Enc = nil) and (Length(RawBytes) >= 2) and (RawBytes[0] = $FE) and (RawBytes[1] = $FF) then
  begin
    Enc := TEncoding.BigEndianUnicode;
    IsUTF16BE := True;
  end;

  // Remove incomplete UTF-16 code units and trailing surrogate pairs
  if Truncated and (IsUTF16LE or IsUTF16BE) then
  begin
    RawLength := Length(RawBytes);

    if (RawLength mod 2) <> 0 then
      Dec(RawLength);

    if RawLength >= 2 then
    begin
      if IsUTF16LE then
        CodeUnit := RawBytes[RawLength - 2] or (RawBytes[RawLength - 1] shl 8)
      else
        CodeUnit := (RawBytes[RawLength - 2] shl 8) or RawBytes[RawLength - 1];

      // A trailing high surrogate requires the next code unit
      if (CodeUnit >= $D800) and (CodeUnit <= $DBFF) then
        Dec(RawLength, 2);
    end;

    SetLength(RawBytes, RawLength);
    ABytesRead := RawLength;
  end;

  // Auto: strict UTF-8 check, then fall back to system ANSI
  if IsUTF8 or (Enc = nil) then
  begin
    Decoded := TryDecodeUTF8Strict(RawBytes, Probe);

    // Retry only by removing an incomplete trailing UTF-8 sequence
    if not Decoded and Truncated then
    begin
      for I := 1 to 3 do
      begin
        if Length(RawBytes) <= I then
          Break;

        SetLength(ProbeBytes, Length(RawBytes) - I);
        Move(RawBytes[0], ProbeBytes[0], Length(ProbeBytes));

        if TryDecodeUTF8Strict(ProbeBytes, Probe) then
        begin
          RawBytes := ProbeBytes;
          ABytesRead := Length(RawBytes);
          Decoded := True;
          Break;
        end;
      end;
    end;

    if Decoded then
    begin
      Enc := TEncoding.UTF8;
      UText := Probe;
    end
    else if IsUTF8 then
      Exit
    else
      Enc := TEncoding.ANSI;
  end;

  if UText = string.Empty then
  begin
    try
      UText := Enc.GetString(RawBytes);
    except
      Exit;
    end;
  end;

  // Strip a leading BOM from the decoded text
  if (Length(UText) > 0) and (UText[1] = #$FEFF) then
    Delete(UText, 1, 1);

  if (AStartLine >= 1) or (AEndLine >= 1) then
    UResult := ExtractTextLineRange(UText, AStartLine, AEndLine, ATotalLines)
  else
  begin
    Lines := TStringList.Create;
    try
      Lines.Text := UTF8Encode(UText);
      ATotalLines := Lines.Count;
    finally
      Lines.Free;
    end;

    UResult := UText;
  end;

  // Encode as UTF-8 bytes into the AnsiString result
  AContent := string(UTF8Encode(UResult));
  SetCodePage(rawbytestring(AContent), CP_UTF8, False);

  Result := True;
end;

function ReadTextFileSafe(const APath: string; out AContent: string; AEncoding: TFileEncoding): boolean;
var
  TotalLines: integer;
  BytesRead: int64;
  FileSize: int64;
begin
  Result := ReadTextFileSafe(APath, AContent, AEncoding, 0, -1, 0, TotalLines, BytesRead, FileSize);
end;

function ReadTextFileSafe(const APath: string; out AContent: string): boolean;
begin
  Result := ReadTextFileSafe(APath, AContent, feAuto);
end;

function WriteTextFileSafe(const APath, AContent: string): boolean;
var
  Stream: TFileStream;
begin
  Result := False;
  ForceDirectories(ExtractFileDir(APath));
  try
    Stream := TFileStream.Create(APath, fmCreate);
    try
      if Length(AContent) > 0 then
        Stream.WriteBuffer(AContent[1], Length(AContent));
      Result := True;
    finally
      Stream.Free;
    end;
  except
    Result := False;
  end;
end;

function ParseIPv4(const AHost: string; out O1, O2, O3, O4: integer): boolean;
var
  Parts: array[0..3] of integer;
  S: string;
  P, I: integer;
begin
  Result := False;
  O1 := -1;
  O2 := -1;
  O3 := -1;
  O4 := -1;
  S := AHost;
  for I := 0 to 3 do
  begin
    P := Pos('.', S);
    if P = 0 then
    begin
      if I <> 3 then
        Exit;
      Parts[I] := StrToIntDef(S, -1);
    end
    else
    begin
      if I = 3 then
        Exit;
      Parts[I] := StrToIntDef(Copy(S, 1, P - 1), -1);
      S := Copy(S, P + 1, MaxInt);
    end;
    if (Parts[I] < 0) or (Parts[I] > 255) then
      Exit;
  end;
  O1 := Parts[0];
  O2 := Parts[1];
  O3 := Parts[2];
  O4 := Parts[3];
  Result := True;
end;

function IsLocalhostAddress(const AHost: string): boolean;
var
  H: string;
  O1, O2, O3, O4: integer;
begin
  Result := False;
  H := LowerCase(Trim(AHost));
  if (H = 'localhost') or (H = 'localhost.localdomain') then
    Exit(True);
  // IPv6 loopback and unspecified
  if (H = '::1') or (H = '::') then
    Exit(True);
  // IPv4-mapped IPv6 pointing at loopback
  if Copy(H, 1, 7) = '::ffff:' then
    Exit(IsLocalhostAddress(Copy(H, 8, MaxInt)));
  // IPv4 loopback and "this network"
  if ParseIPv4(H, O1, O2, O3, O4) then
    if (O1 = 0) or (O1 = 127) then
      Exit(True);
end;

function IsPrivateAddress(const AHost: string): boolean;
var
  H, FirstWord, Embedded: string;
  O1, O2, O3, O4: integer;
  P: integer;
begin
  Result := False;
  H := LowerCase(Trim(AHost));
  // Strip IPv6 zone ID like %eth0
  P := Pos('%', H);
  if P > 0 then
    H := Copy(H, 1, P - 1);
  // IPv4-mapped IPv6, recurse on the embedded IPv4
  if Copy(H, 1, 7) = '::ffff:' then
  begin
    Embedded := Copy(H, 8, MaxInt);
    Exit(IsPrivateAddress(Embedded));
  end;
  if ParseIPv4(H, O1, O2, O3, O4) then
  begin
    if O1 = 10 then
      Exit(True);
    // 100.64.0.0/10 carrier-grade NAT
    if (O1 = 100) and (O2 >= 64) and (O2 <= 127) then
      Exit(True);
    // 169.254.0.0/16 link-local
    if (O1 = 169) and (O2 = 254) then
      Exit(True);
    // 172.16.0.0/12 private
    if (O1 = 172) and (O2 >= 16) and (O2 <= 31) then
      Exit(True);
    // 192.168.0.0/16 private
    if (O1 = 192) and (O2 = 168) then
      Exit(True);
    // 198.18.0.0/15 benchmark
    if (O1 = 198) and (O2 >= 18) and (O2 <= 19) then
      Exit(True);
    // 224.0.0.0/4 multicast
    if (O1 >= 224) and (O1 <= 239) then
      Exit(True);
    // 240.0.0.0/4 reserved, includes 255.255.255.255
    if O1 >= 240 then
      Exit(True);
    Exit;
  end;
  // IPv6: take the first hex group
  P := Pos(':', H);
  if P > 0 then
    FirstWord := Copy(H, 1, P - 1)
  else
    FirstWord := H;
  if FirstWord = '' then
    Exit;
  // Link-local fe80::/10, first group fe80 to febf
  if (Length(FirstWord) >= 3) and (Copy(FirstWord, 1, 2) = 'fe') and (FirstWord[3] in ['8', '9', 'a', 'b']) then
    Exit(True);
  // Unique local fc00::/7
  if (Length(FirstWord) >= 2) and ((Copy(FirstWord, 1, 2) = 'fc') or (Copy(FirstWord, 1, 2) = 'fd')) then
    Exit(True);
  // Multicast ff00::/8
  if (Length(FirstWord) >= 2) and (Copy(FirstWord, 1, 2) = 'ff') then
    Exit(True);
end;

function IsSafeHttpUrl(const AUrl: string; out AHost: string): boolean;
var
  U: string;
  P: integer;
begin
  Result := False;
  AHost := '';
  U := Trim(AUrl);
  if Copy(LowerCase(U), 1, 7) = 'http://' then
    U := Copy(U, 8, MaxInt)
  else if Copy(LowerCase(U), 1, 8) = 'https://' then
    U := Copy(U, 9, MaxInt)
  else
    Exit;
  // IPv6 literal in brackets: [::1], [2001:db8::1]:8080
  if (Length(U) > 0) and (U[1] = '[') then
  begin
    P := Pos(']', U);
    if P = 0 then
      Exit;
    AHost := LowerCase(Copy(U, 2, P - 2));
    Result := AHost <> '';
    Exit;
  end;
  // IPv4 or hostname, stop at port, path or query
  P := 1;
  while (P <= Length(U)) and not (U[P] in ['/', '?', '#', ':']) do
    Inc(P);
  AHost := LowerCase(Copy(U, 1, P - 1));
  Result := AHost <> '';
end;

function NormalizeGlobPattern(const APattern: string): string;
var
  I, BracketEnd: integer;
begin
  Result := APattern;
  // Strip git-style **/ prefix, FindAllFiles is already recursive
  if (Copy(Result, 1, 3) = '**/') or (Copy(Result, 1, 3) = '**\') then
    Delete(Result, 1, 3)
  else if Copy(Result, 1, 2) = '**' then
    Result := '*' + Copy(Result, 3, MaxInt);
  // Replace [Xy] classes with first character, Windows FS is case-insensitive
  I := 1;
  while I <= Length(Result) do
  begin
    if Result[I] = '[' then
    begin
      BracketEnd := Pos(']', Result, I);
      if BracketEnd > I + 1 then
      begin
        Result := Copy(Result, 1, I - 1) + Result[I + 1] + Copy(Result, BracketEnd + 1, MaxInt);
        Inc(I);
        Continue;
      end;
    end;
    Inc(I);
  end;
  // Normalize slashes to platform delimiters
  Result := StringReplace(Result, '/', PathDelim, [rfReplaceAll]);
end;

function ExpandBracePatterns(const APattern: string): TStringList;
var
  P1, P2, I, Start: integer;
  Prefix, Suffix, Body, Item: string;
begin
  Result := TStringList.Create;
  Result.CaseSensitive := False;
  Result.Duplicates := dupIgnore;
  P1 := Pos('{', APattern);
  if P1 = 0 then
  begin
    Result.Add(APattern);
    Exit;
  end;
  P2 := Pos('}', APattern, P1 + 1);
  if P2 = 0 then
  begin
    Result.Add(APattern);
    Exit;
  end;
  Prefix := Copy(APattern, 1, P1 - 1);
  Suffix := Copy(APattern, P2 + 1, MaxInt);
  Body := Copy(APattern, P1 + 1, P2 - P1 - 1);
  Start := 1;
  for I := 1 to Length(Body) + 1 do
  begin
    if (I > Length(Body)) or (Body[I] = ',') then
    begin
      Item := Copy(Body, Start, I - Start);
      Start := I + 1;
      Result.AddStrings(ExpandBracePatterns(Prefix + Item + Suffix));
    end;
  end;
end;

function LoadGitignorePatterns(const ARootPath: string): TStringList;
var
  GitignorePath: string;
  Lines: TStringList;
  I: integer;
  S: string;
begin
  Result := TStringList.Create;
  GitignorePath := IncludeTrailingPathDelimiter(ARootPath) + '.gitignore';
  if not FileExists(GitignorePath) then
    Exit;
  Lines := TStringList.Create;
  try
    try
      Lines.LoadFromFile(GitignorePath);
    except
      Exit;
    end;
    for I := 0 to Lines.Count - 1 do
    begin
      S := Trim(Lines[I]);
      if (S = '') or (S[1] = '#') or (S[1] = '!') then
        Continue;
      Result.Add(LowerCase(StringReplace(S, '\', '/', [rfReplaceAll])));
    end;
  finally
    Lines.Free;
  end;
end;

function IsIgnoredByGitignore(const ARelPath: string; APatterns: TStringList): boolean;
var
  I: integer;
  P, LowPath, LowName: string;
  SlashPos: integer;
begin
  Result := False;
  if (APatterns = nil) or (APatterns.Count = 0) then
    Exit;
  LowPath := '/' + LowerCase(StringReplace(ARelPath, '\', '/', [rfReplaceAll]));
  SlashPos := LastDelimiter('/', LowPath);
  if SlashPos > 0 then
    LowName := Copy(LowPath, SlashPos + 1, MaxInt)
  else
    LowName := LowPath;
  for I := 0 to APatterns.Count - 1 do
  begin
    P := APatterns[I];
    // Directory pattern with trailing slash matches any /dir/ segment
    if (Length(P) > 0) and (P[Length(P)] = '/') then
    begin
      Delete(P, Length(P), 1);
      if Pos('/' + P + '/', LowPath) > 0 then
        Exit(True);
    end
    // Root-anchored pattern matches from the root only
    else if (Length(P) > 0) and (P[1] = '/') then
    begin
      Delete(P, 1, 1);
      if Copy(LowPath, 2, Length(P) + 1) = P + '/' then
        Exit(True)
      else if LowPath = '/' + P then
        Exit(True);
    end
    // Pattern with a slash matches as a path suffix
    else if Pos('/', P) > 0 then
    begin
      if Pos('/' + P + '/', LowPath) > 0 then
        Exit(True);
    end
    // Simple name or glob matches the basename only
    else if MatchesMask(LowName, P) then
      Exit(True);
  end;
end;

function FindCompactionCutPoint(AMessages: TJSONArray; AKeepLast: integer; AExcludeCurrentRun: boolean = False): integer;
var
  I: integer;
  MsgObj: TJSONObject;
  Role: string;
begin
  Result := -1;
  if (AMessages = nil) or (AMessages.Count <= AKeepLast + 2) then
    Exit;

  I := AMessages.Count - AKeepLast;
  while I > 1 do
  begin
    if AMessages.Items[I].JSONType <> jtObject then
    begin
      Dec(I);
      Continue;
    end;

    MsgObj := TJSONObject(AMessages.Items[I]);

    // Ignore service and protected current-run messages
    if MsgObj.Get('_service', False) or (AExcludeCurrentRun and MsgObj.Get('_current_run', False)) then
    begin
      Dec(I);
      Continue;
    end;

    Role := MsgObj.Get('role', '');

    // Safe cut: right before a user message or a plain assistant (no pending tool calls)
    if (Role = 'user') or ((Role = 'assistant') and (MsgObj.Find('tool_calls') = nil)) then
    begin
      Result := I;
      Exit;
    end;

    Dec(I);
  end;
end;

function BuildContextMessageJson(AData: TJSONData; AIncludeThinking: boolean = False): string;
var
  MsgObj: TJSONObject;
  CopyObj: TJSONObject;
begin
  Result := string.Empty;

  if (AData = nil) or (AData.JSONType <> jtObject) then
    Exit;

  MsgObj := TJSONObject(AData);

  // Service messages are kept in chat history but never sent to the model
  if MsgObj.Get('_service', False) then
    Exit;

  CopyObj := TJSONObject(MsgObj.Clone);
  try
    CopyObj.Delete('_current_run');
    if not AIncludeThinking then
      CopyObj.Delete('thinking');
    Result := CopyObj.AsJSON;
  finally
    CopyObj.Free;
  end;
end;

function BuildRequestMessagesJson(AMessages: TJSONArray): string;
var
  I: integer;
  MsgJson: string;
  IncludeThinking: boolean;
  ResultArr: TJSONArray;
begin
  Result := '[]';
  if AMessages = nil then
    Exit;

  ResultArr := TJSONArray.Create;
  try
    for I := 0 to AMessages.Count - 1 do
    begin
      IncludeThinking := True;

      MsgJson := BuildContextMessageJson(AMessages.Items[I], IncludeThinking);
      if MsgJson <> string.Empty then
        ResultArr.Add(GetJSON(MsgJson));
    end;

    Result := ResultArr.AsJSON;
  finally
    ResultArr.Free;
  end;
end;

procedure TruncateOldToolResults(AMessages: TJSONArray; AKeepRecent, AMaxBytes: integer);
var
  I, Total, Seen, Cut: integer;
  MsgObj: TJSONObject;
  Content: string;
begin
  if AMessages = nil then
    Exit;

  Total := 0;
  for I := 0 to AMessages.Count - 1 do
  begin
    if AMessages.Items[I].JSONType <> jtObject then
      Continue;

    MsgObj := TJSONObject(AMessages.Items[I]);
    if MsgObj.Get('role', '') = 'tool' then
      Inc(Total);
  end;

  Seen := 0;
  for I := 0 to AMessages.Count - 1 do
  begin
    if AMessages.Items[I].JSONType <> jtObject then
      Continue;

    MsgObj := TJSONObject(AMessages.Items[I]);
    if MsgObj.Get('role', '') <> 'tool' then
      Continue;

    Inc(Seen);
    if Seen > Total - AKeepRecent then
      Continue;

    Content := MsgObj.Get('content', '');
    if Length(Content) <= AMaxBytes then
      Continue;

    Cut := AMaxBytes;

    // Avoid cutting a UTF-8 character in the middle
    while (Cut > 0) and ((Ord(Content[Cut + 1]) and $C0) = $80) do
      Dec(Cut);

    MsgObj.Strings['content'] := Copy(Content, 1, Cut) + Format(rsOllamaUtils_TruncatedMarker, [Length(Content)]);
  end;
end;

procedure FilterHistoryToChat(AMessages: TJSONArray);
var
  I: integer;
  MsgObj: TJSONObject;
  Role: string;
begin
  if AMessages = nil then
    Exit;

  for I := AMessages.Count - 1 downto 0 do
  begin
    if AMessages.Items[I].JSONType <> jtObject then
    begin
      AMessages.Delete(I);
      Continue;
    end;

    MsgObj := TJSONObject(AMessages.Items[I]);
    Role := MsgObj.Get('role', string.Empty);

    // Keep system messages in their original positions
    if (Role <> 'system') and (Role <> 'user') and (Role <> 'assistant') then
    begin
      AMessages.Delete(I);
      Continue;
    end;

    if Role = 'assistant' then
    begin
      // Tool calls are internal agent operations, not final answers
      if MsgObj.Find('tool_calls') <> nil then
      begin
        AMessages.Delete(I);
        Continue;
      end;

      MsgObj.Delete('thinking');
    end;
  end;
end;

function GetIntArg(AArgs: TJSONObject; const AName: string; ADefault: int64): int64;
var
  Data: TJSONData;
  S: string;
  F: double;
  FS: TFormatSettings;
begin
  Result := ADefault;
  if AArgs = nil then
    Exit;
  Data := AArgs.Find(AName);
  if Data = nil then
    Exit;
  case Data.JSONType of
    jtNumber:
      Result := Data.AsInt64;
    jtBoolean:
      if Data.AsBoolean then
        Result := 1
      else
        Result := 0;
    jtString:
    begin
      S := Trim(Data.AsString);
      if TryStrToInt64(S, Result) then
        Exit;
      // Some models send "102400.0", accept and round with a fixed
      // dot separator so the value parses on any locale
      FS := DefaultFormatSettings;
      FS.DecimalSeparator := '.';
      FS.ThousandSeparator := #0;
      if TryStrToFloat(S, F, FS) then
        Result := Round(F)
      else
        Result := ADefault;
    end;
    else
      ;
  end;
end;

function GetBoolArg(AArgs: TJSONObject; const AName: string; ADefault: boolean): boolean;
var
  Data: TJSONData;
  S: string;
begin
  Result := ADefault;
  if AArgs = nil then
    Exit;
  Data := AArgs.Find(AName);
  if Data = nil then
    Exit;
  case Data.JSONType of
    jtBoolean:
      Result := Data.AsBoolean;
    jtNumber:
      Result := Data.AsInt64 <> 0;
    jtString:
    begin
      S := LowerCase(Trim(Data.AsString));
      if (S = 'true') or (S = '1') or (S = 'yes') or (S = 'on') then
        Result := True
      else if (S = 'false') or (S = '0') or (S = 'no') or (S = 'off') then
        Result := False;
    end;
    else
      ;
  end;
end;

function IsJunkFileForFind(const ARelPath: string): boolean;
var
  Low: string;
begin
  Low := '/' + LowerCase(StringReplace(ARelPath, '\', '/', [rfReplaceAll])) + '/';
  Result := (Pos('/.git/', Low) > 0) or (Pos('/.svn/', Low) > 0) or (Pos('/.hg/', Low) > 0);
end;

function PatternLooksLikeRegex(const APattern: string): boolean;
var
  I: integer;
begin
  Result := False;
  if APattern = '' then
    Exit;
  // Line anchors at boundaries
  if (APattern[1] = '^') or (APattern[Length(APattern)] = '$') then
    Exit(True);
  // Escaped character classes or escaped metacharacters
  for I := 1 to Length(APattern) - 1 do
  begin
    if APattern[I] = '\' then
    begin
      if APattern[I + 1] in ['w', 'W', 'd', 'D', 's', 'S', 'b', 'B', '.', '(', ')', '[', ']', '{', '}',
        '+', '*', '?', '^', '$', '|', '\'] then
        Exit(True);
    end;
  end;
  // Alternation with no surrounding spaces
  for I := 2 to Length(APattern) - 1 do
    if (APattern[I] = '|') and (APattern[I - 1] <> ' ') and (APattern[I + 1] <> ' ') then
      Exit(True);
end;

function IsSensitiveFile(const AFullPath: string): boolean;
var
  Low, Name, Ext: string;
begin
  Result := False;
  Low := '/' + LowerCase(StringReplace(AFullPath, '\', '/', [rfReplaceAll])) + '/';
  // Credential directories anywhere in the path
  if (Pos('/.ssh/', Low) > 0) or (Pos('/.aws/', Low) > 0) or (Pos('/.gnupg/', Low) > 0) then
    Exit(True);
  Name := LowerCase(ExtractFileName(AFullPath));
  Ext := LowerCase(ExtractFileExt(AFullPath));
  // Private key and certificate containers
  if (Ext = '.key') or (Ext = '.pfx') or (Ext = '.p12') or (Ext = '.pem') then
    Exit(True);
  // Environment files
  if (Name = '.env') or (Copy(Name, 1, 5) = '.env.') then
    Exit(True);
  // SSH private keys without extension
  if (Name = 'id_rsa') or (Name = 'id_ed25519') or (Name = 'id_ecdsa') or (Name = 'id_dsa') then
    Exit(True);
end;

function HistoryToJSONData(const AHistory: string): TJSONData;
begin
  // Convert valid history JSON into a native JSON value
  if Trim(AHistory) = string.Empty then
    Exit(TJSONArray.Create);

  try
    Result := GetJSON(AHistory);
    if Result is TJSONArray then
      Exit;

    Result.Free;
  except
    ; // Preserve invalid history as a string
  end;

  Result := TJSONString.Create(AHistory);
end;

function HistoryFromJSON(AData: TJSONData): string;
begin
  Result := string.Empty;

  if AData is TJSONArray then
    Result := AData.AsJSON
  else if AData is TJSONString then
    Result := AData.AsString;
end;

function TerminalOutputHasText(const AText: string): boolean;
var
  I: SizeInt;
  C: byte;
begin
  Result := False;
  I := 1;

  while I <= Length(AText) do
  begin
    C := Ord(AText[I]);

    // Skip internal color markers and their color values
    if C = 2 then
    begin
      Inc(I, 2);
      Continue;
    end;

    // Skip ANSI escape sequences
    if C = 27 then
    begin
      Inc(I);
      if I <= Length(AText) then
      begin
        if AText[I] = '[' then
        begin
          Inc(I);
          while I <= Length(AText) do
          begin
            C := Ord(AText[I]);
            Inc(I);
            if (C >= $40) and (C <= $7E) then
              Break;
          end;
        end
        else if AText[I] = ']' then
        begin
          Inc(I);
          while I <= Length(AText) do
          begin
            if AText[I] = #7 then
            begin
              Inc(I);
              Break;
            end;

            if (AText[I] = #27) and (I < Length(AText)) and (AText[I + 1] = '\') then
            begin
              Inc(I, 2);
              Break;
            end;

            Inc(I);
          end;
        end
        else
          Inc(I);
      end;
      Continue;
    end;

    // Ignore whitespace and non-printable control characters
    if (C <= 32) or (C = 127) then
    begin
      Inc(I);
      Continue;
    end;

    Result := True;
    Exit;
  end;
end;

function AgentModeToString(AMode: TAgentMode): string;
begin
  case AMode of
    amTalk: Result := 'talk';
    amTask: Result := 'task';
    amPlan: Result := 'plan';
    amInterview: Result := 'interview';
    else
      ;
  end;
end;

function TryStrToAgentMode(const AValue: string; out AMode: TAgentMode): boolean;
begin
  Result := True;

  if SameText(Trim(AValue), 'talk') then
    AMode := amTalk
  else if SameText(Trim(AValue), 'task') then
    AMode := amTask
  else if SameText(Trim(AValue), 'plan') then
    AMode := amPlan
  else if SameText(Trim(AValue), 'interview') then
    AMode := amInterview
  else
    Result := False;
end;

function NextAgentMode(AMode: TAgentMode): TAgentMode;
begin
  case AMode of
    amTalk: Result := amTask;
    amTask: Result := amPlan;
    amPlan: Result := amInterview;
    amInterview: Result := amTalk;
    else
      ;
  end;
end;

function BuildProgressBar(ACompleted, ATotal: integer; ABrackets: boolean = False): string;
var
  I: integer;
begin
  if ABrackets then
    Result := '['
  else
    Result := '';

  for I := 1 to ATotal do
    if I <= ACompleted then
      Result := Result + '█'
    else
      Result := Result + '░';

  if ABrackets then
    Result := Result + ']';
end;

function ContextStrategyToString(AStrategy: TAgentContextStrategy): string;
begin
  case AStrategy of
    acsContinue: Result := 'continue';
    acsSummarize: Result := 'summarize';
    else
      Result := string.Empty;
  end;
end;

function TryStrToContextStrategy(const AValue: string; out AStrategy: TAgentContextStrategy): boolean;
begin
  Result := True;

  if SameText(Trim(AValue), 'continue') then
    AStrategy := acsContinue
  else if SameText(Trim(AValue), 'summarize') then
    AStrategy := acsSummarize
  else
    Result := False;
end;

function FormatTokenCountK(AValue: int64): string;
begin
  if AValue < 0 then
    AValue := 0;

  Result := IntToStr((AValue + 500) div 1000) + 'K';
end;

end.
