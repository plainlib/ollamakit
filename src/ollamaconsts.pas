//-----------------------------------------------------------------------------------
//  OllamaKit Package © 2026 by Alexander Tverskoy
//  Licensed under the MIT License
//  You may obtain a copy of the License at https://opensource.org/licenses/MIT
//-----------------------------------------------------------------------------------

unit OllamaConsts;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, LResources, OllamaUtils;

const
  TAG_PULL = 1;
  TAG_MODEL = 2;
  TAG_LOADING = 3;
  TAG_SEPARATOR = 4;
  TAG_CONNECTION = 5;
  TAG_SERVER = 6;
  TAG_KEEPALIVE = 7;
  TAG_STOP_ALL = 8;
  TAG_GROUP = 9;
  MONITOR_RETRY_INTERVAL = 15000;
  THINKING_VISIBLE_LINES = 10;

  INTERACTIVE_COMMANDS =
    '|del|erase|rd|rmdir|ssh|ssh.exe|ssh-keygen|ssh-keygen.exe|scp|scp.exe|sftp|sftp.exe|' +
    'ftp|ftp.exe|telnet|telnet.exe|rlogin|rlogin.exe|mosh|plink|putty|vim|vim.exe|vi|nano|nano.exe|emacs|emacs.exe|ne|micro|joe|' +
    'less|less.exe|more|more.exe|man|man.exe|most|bat|top|htop|btop|atop|glances|nmon|watch|' +
    'tmux|screen|mc|ranger|nnn|lf|yazi|python|python.exe|python3|python3.exe|ipython|ipython.exe|' +
    'node|node.exe|deno|bun|irb|pry|ghci|lua|lua.exe|psql|psql.exe|mysql|mysql.exe|sqlite3|mongosh|redis-cli|' +
    'sqlcmd|sqlcmd.exe|gdb|gdb.exe|lldb|fdb|debug|diskpart|diskpart.exe|wsl|wsl.exe|powershell|powershell.exe|pwsh|pwsh.exe|' +
    'cmd|cmd.exe|sudo|su|passwd|doas|login|gpg|openssl|ollama|ollama.exe|choice|pause|';

  GIT_SENSITIVE_PATHSPEC =
    ' -- . ' + '":(exclude,glob)**/.ssh/**" ' + '":(exclude,glob)**/.aws/**" ' + '":(exclude,glob)**/.gnupg/**" ' +
    '":(exclude,glob)**/*.key" ' + '":(exclude,glob)**/*.pfx" ' + '":(exclude,glob)**/*.p12" ' +
    '":(exclude,glob)**/*.pem" ' + '":(exclude,glob)**/.env" ' + '":(exclude,glob)**/.env.*" ' +
    '":(exclude,glob)**/id_rsa" ' + '":(exclude,glob)**/id_ed25519" ' + '":(exclude,glob)**/id_ecdsa" ' + '":(exclude,glob)**/id_dsa"';

  // Stable names for TAgentFeature members, order must match the enum
  FEATURE_NAMES: array[TAgentFeature] of string = (
    'afFileTools', 'afExecCommand', 'afGit', 'afInteractive', 'afFinish', 'afWebTools', 'afPlanning', 'afSkills'
    );

  cAgentContextWarning =
    'The context window is almost full. Do not call any tools. Briefly summarize the work completed so far, describe the current state and remaining tasks, and finish your response now.';

resourcestring

  { OllamaManager }
  rsPullModelMenu = 'Pull Model...';
  rsStopAllMenu = 'Stop All';
  rsServerMenu = 'Server...';
  rsStartMenu = 'Start';
  rsStopMenu = 'Stop';
  rsCloneMenu = 'Clone...';
  rsCloneParametersCaption = 'Model Parameters';
  rsDeleteMenu = 'Delete';
  rsMoveToGroupMenu = 'Move to group...';
  rsMoveToGroupCaption = 'Model group';
  rsMoveToGroupPrompt = 'Select or enter a group:';
  rsNoGroup = '(No group)';
  rsAddToFavoritesMenu = 'Add to favorites';
  rsRemoveFromFavoritesMenu = 'Remove from favorites';
  rsCopyNameMenu = 'Copy Name';
  rsRenameAliasMenu = 'Rename Alias...';
  rsRenameAliasCaption = 'Model Alias';
  rsRenameAliasPrompt = 'Enter an alias (leave empty to remove it):';
  rsUpdateMenu = 'Update';
  rsTestMenu = 'Benchmark';
  rsTestingPercent = 'Benchmarking... %d%%';
  rsInfoMenu = 'Info...';
  rsLoadingModel = '%s (loading)';
  rsLoadingModelPercent = '%s (loading) %d%%';
  rsLoadingPercent = 'Loading... %d%%';
  rsCancelPullMenu = 'Cancel';
  rsStartingPercent = 'Starting... %d%%';
  rsDeleteConfirm = 'Delete model "%s"?';
  rsPullCaption = 'Pull Ollama model';
  rsPullPrompt = 'Model Name (e.g. llama3.2):';
  rsServerCaption = 'Ollama Server';
  rsServerPrompt = 'Server URL (e.g. http://localhost:11434):';
  rsInfoModelName = 'Model Name';
  rsInfoMetadataError = 'Error fetching metadata: %s';
  rsInfoRunningHeader = 'Running';
  rsInfoModelParameters = 'Model Parameters';
  rsInfoStatusLoaded = 'loaded';
  rsInfoStatusNotLoaded = 'not loaded';
  rsInfoFormat = 'Format: %s';
  rsInfoFamily = 'Family: %s';
  rsInfoParameters = 'Parameters: %s';
  rsInfoQuantization = 'Quantization: %s';
  rsInfoCapabilities = 'Capabilities: %s';
  rsInfoThinkingModesUnknown = 'Thinking modes: not specified';
  rsInfoThinkingUnsupported = 'Thinking: not supported';
  rsInfoModified = 'Modified: %s';
  rsInfoTotalMemory = 'Total memory: %s';
  rsInfoVram = 'VRAM: %s (%d%% GPU)';
  rsInfoContextLength = 'Context length: %d';
  rsInfoUnloadsAt = 'Unloads at: %s';
  rsInfoStatus = 'Status: %s';
  rsInfoCloudModel = '(cloud model)';
  rsHttpError = 'HTTP %d: %s';
  rsConnectionError = 'Connection error';
  rsConnectingStatus = 'Connecting...';
  rsDisconnectedStatus = 'Server unavailable (click to retry)';
  rsConnectMenu = 'Connect';
  rsDisconnectMenu = 'Disconnect';
  rsInfoModelSize = 'Model size: %s';
  rsKeepAliveMenu = 'Keep Alive';
  rsKeepAliveForever = 'Forever';
  rsKeepAlive1Hour = '1 hour';
  rsKeepAlive2Hours = '2 hours';
  rsKeepAlive3Hours = '3 hours';
  rsTestResultsCaption = 'Performance results';
  rsTestLoadDuration = 'Load duration';
  rsTestPromptTokens = 'Prompt tokens';
  rsTestPromptEvalTime = 'Prompt eval time';
  rsTestPromptEvalRate = 'Prompt eval rate';
  rsTestGeneratedTokens = 'Generated tokens';
  rsTestGenerationTime = 'Generation time';
  rsTestGenerationRate = 'Generation rate';
  rsTestTotalDuration = 'Total duration';
  rsStar = '★ ';
  rsInvalidBenchmarkResponse = 'Invalid benchmark response';
  rsInvalidModelListResponse = 'Invalid model list response from Ollama';
  rsSocketError = 'Socket error %d: %s';
  rsEmptyErrorResponse = 'Empty error response from server';
  rsEmptyMessages = 'Empty messages';
  rsStreamingRequestFailed = 'Streaming request failed';
  rsCancelled = 'Cancelled';
  rsCancelledByUser = 'Cancelled by user';
  rsPullInterrupted = 'Pull interrupted before completion';
  rsEmptyServerResponse = 'Empty response from server';
  rsInfoThinkingModes = 'Thinking modes: %s';
  rsInfoThinkingDefault = 'Thinking default: %s';

  { OllamaAgent }
  rsError = 'error: ';
  rsProjectAppNameNotConfigured = 'application name is not configured';
  rsProjectsHeader = 'Projects:';
  rsProjectPromptUpdated = 'projectprompt updated';
  rsProjectNameEmpty = 'project name cannot be empty';
  rsProjectAlreadyExists = 'project already exists: %s';
  rsProjectSaveFailed = 'failed to save project';
  rsProjectSaveCurrentFailed = 'failed to save current project';
  rsProjectRenameFailed = 'failed to rename project directory';
  rsProjectSaveRenamedFailed = 'failed to save renamed project';
  rsProjectDirectoryCreateFailed = 'failed to create project directory';
  rsProjectSaveNewFailed = 'failed to save new project';
  rsProjectNotFound = 'project not found: %s';
  rsProjectLoadFailed = 'failed to load project: %s';
  rsProjectRemoveUsage = 'usage: remove project <name>';
  rsProjectLoadFallbackFailed = 'failed to load fallback project: %s';
  rsProjectDeleteFailed = 'failed to delete project directory';
  rsProjectCreateDefaultFailed = 'failed to create default project';
  rsProjectDeleted = 'project deleted: %s';
  rsProjectDeletedCurrent = 'project deleted: %s%sproject = %s';
  rsProjectUnknownCommand = 'unknown project command';
  rsModelNoToolSupport = 'Model "%s" does not support tool calling. Switch to a tool-capable model or run "set tools none".';
  rsModelUnavailable = 'Model "%s" is not available on the server. Run "models" to list installed models, or "ollama pull %s" to download it.';
  rsModelNoToolSupportCaps =
    'Model "%s" does not support tool calling (capabilities: %s). Switch to a tool-capable model or run "set tools none".';
  rsCommandNoOutput = 'Command produced no output (exit code 1)';
  rsCommandNoOutputExitCode = '(command produced no output, exit code %d)';
  rsCommandExitCode = 'Exit code: %d';
  rsAgentManagerNotAssigned = 'OllamaManager is not assigned';
  rsAgentModelNameEmpty = 'ModelName is empty';
  rsAgentMaxPlanRequests = 'Maximum planning requests reached (%d)';
  rsAgentChatRejected = 'Chat rejected by host';
  rsAgentLLMError = 'LLM error';
  rsAgentContextLengthHint = 'hint: use "cls" to clear history, or "set numctx <larger>" to raise the window';
  rsAgentInvalidLLMJson = 'Invalid JSON from LLM (final=%d, content=%d, thinking=%d)';
  rsAgentEmptyResponseRetries = 'The model returned an empty response after multiple retries';
  rsAgentInterviewAskRetries = 'The model did not submit the interview question through ask_user after multiple attempts';
  rsAgentPlanCompletionRetries = 'Plan step was not explicitly completed after multiple attempts';
  rsAgentContinuationStarted = 'Task continuation from the previous chat';
  rsAgentContinuationTaskLabel = 'Original task:';
  rsAgentContinuationSummaryLabel = 'Progress summary:';
  rsAgentConfig_PropContextStrategyDesc = 'Context exhaustion strategy: continue in a new chat or summarize the existing history';
  rsAgentConfig_PropContextReserveDesc = 'Token reserve that triggers context continuation before the context window is exhausted';
  rsAgentConfig_ErrContextStrategy = 'contextstrategy must be continue or summarize';
  rsAgentConfig_ErrContextReserve = 'contextreserve must be a non-negative integer';
  rsAgentConfig_BehContextContinue =
    'Automatically creates a new chat and continues the task when the context window approaches its limit.';
  rsAgentConfig_BehContextSummarize =
    'Summarizes older conversation history to reduce context usage instead of creating a new chat.';
  rsAgentConfig_BehContextReserveDefault =
    'Default value is 5000 tokens.';
  rsAgentConfig_BehContextReserveZero =
    'Zero disables the reserve and triggers continuation only when the context window is exhausted.';
  rsAgentConfig_BehContextReserveLarge =
    'If the reserve is greater than or equal to the context window, the trigger is moved to the context limit.';
  rsAgentConfig_ChatArchive = 'archive or restore the active chat; 1 = archive, 0 = restore; no value archives';
  rsAgentConfig_ScArchiveChat = 'archive or restore the active chat';

  { TermManager }
  rsTermDirectoryNotFound = 'Directory not found: %s';
  rsTermAgentNotAttached = 'agent is not attached';
  rsTermRemoveChatUsage = 'usage: remove chat <name>';
  rsTermChatNotFound = 'chat not found: %s';
  rsTermChatDeleted = 'chat deleted: %s';
  rsTermRemoveUsage = 'usage: remove chat <name> | remove project <name>';
  rsTermUnknownBuiltin = 'Unknown builtin: %s';
  rsTermSetUsage = 'usage: set <name> <value>';
  rsTermPropertyHelpHint = 'use "help" for property lists';
  rsTermSetModeUsage = 'usage: set mode talk|task|plan|interview';
  rsTermSetChatUsage = 'usage: set chat <name>';
  rsTermChatSwitchFailed = 'cannot switch chat';
  rsTermSetChatNameUsage = 'usage: set chatname <name>';
  rsTermPlanCleared = 'Plan cleared';
  rsTermPlanIndentError = 'plan indentation must be exactly two spaces for substeps';
  rsTermPlanTabsError = 'tabs are not supported for plan indentation';
  rsTermPlanSubstepParentError = 'a substep must follow a parent step';
  rsTermPlanSubstepLimitError = 'a plan step cannot contain more than 100 substeps';
  rsTermPlanStepLimitError = 'a plan cannot contain more than 100 steps';
  rsTermPlanEmptyError = 'the plan contains no steps';
  rsTermPlanSaveError = 'failed to save the plan';
  rsTermPlanCreated = 'Plan created. Send a message to start execution.';
  rsTermGetUsage = 'usage: get <name>';
  rsTermNoPlan = 'No plan';
  rsTermNoChats = 'No chats';
  rsTermChatsHeader = 'Chats:';
  rsTermChatsArchiveHeader = 'Archived';
  rsTermNoInstalledSkills = 'No installed skills';
  rsTermNewSkillUsage = 'usage: new skill <name> [text or file]';
  rsTermSkillContentEmpty = 'skill content is empty';
  rsTermSkillYamlHeaderNotClosed = 'YAML header is not closed';
  rsTermSkillCreated = 'skill created: %s';
  rsTermRemoveSkillUsage = 'usage: remove skill <name>';
  rsTermSkillRemoved = 'skill removed: %s';
  rsTermSetSkillUsage = 'usage: set skill <name> from <file>';
  rsTermFileNotFound = 'file not found: %s';
  rsTermSkillUpdated = 'skill updated: %s';
  rsTermSkillCommandUsage = 'usage: skill list|show|new|remove|set|search|fetch';
  rsTermSkillSearchHeader = '## Skill Search';
  rsTermSkillSearchQuery = '> **Query:** %s';
  rsTermSkillSearchFound = '> **Found:** %d';
  rsTermSkillSearchEmpty = '*No skills found.*';
  rsTermSkillSearchId = '- **ID:** `%s`';
  rsTermSkillSearchSource = '- **Source:** `%s`';
  rsTermSkillSearchInstalls = '- **Installs:** %d';
  rsTermDeleteChatConfirm = 'Delete chat "%s"? [y/N]: ';
  rsTermPressEscToCancel = 'Press Esc again to cancel the operation';
  rsTermPressEscToCancelQuestion = 'Press Esc again to cancel the question';
  rsTermPressEscToExit = 'Press Esc again to exit';
  rsTermFetchingModelList = 'Fetching model list from %s ...';
  rsTermFetchingRunningModels = 'Fetching running models from %s ...';
  rsTermFetchingModelInfo = 'Fetching info for %s ...';
  rsTermQueryingServer = 'Querying %s ...';
  rsTermModelListTimeout = 'timeout waiting for model list';
  rsTermRunningModelsTimeout = 'timeout waiting for running models';
  rsTermNoModelsInstalled = '(no models installed)';
  rsTermNoRunningModels = '(no running models)';
  rsTermInstalledModels = 'Installed models (%d):';
  rsTermUnknown = 'unknown';
  rsTermForever = 'Forever';
  rsTermStopping = 'Stopping...';
  rsTermOllamaShowUsage = 'usage: ollama show <model>';
  rsTermOllamaTestUsage = 'usage: ollama test <model>';
  rsTermOllamaPullUsage = 'usage: ollama pull <model>';
  rsTermOllamaRemoveUsage = 'usage: ollama rm <model>';
  rsTermOllamaStopUsage = 'usage: ollama stop <model>';
  rsTermOllamaLoadUsage = 'usage: ollama load <model>';
  rsTermOllamaUnloadUsage = 'usage: ollama unload <model>';
  rsTermOllamaCopyUsage = 'usage: ollama copy <source> <destination>';
  rsTermOllamaCreateUsage = 'usage: ollama create <name> <modelfile-path>';
  rsTermOllamaContextUsage = 'usage: ollama context [tokens], 0 = Ollama default';
  rsTermOllamaContextDefault = 'num_ctx: 0 (Ollama default)';
  rsTermOllamaContextReset = 'context reset to Ollama default';
  rsTermOllamaContextSet = 'context set to %d tokens';
  rsTermOllamaUnknownCommand = 'unknown ollama subcommand: %s';
  rsTermOllamaHelpHint = 'use "ollama help" for the full list';
  rsTermBenchmarkStart = 'Testing model: %s';
  rsTermBenchmarkGenerating = 'Generating benchmark text (512 tokens max)...';
  rsTermBenchmarkInvalidResponse = 'invalid benchmark response';
  rsTermBenchmarkResults = 'Performance results:';
  rsTermBenchmarkLoadDuration = 'Load duration:';
  rsTermBenchmarkPromptTokens = 'Prompt tokens:';
  rsTermBenchmarkPromptEvalTime = 'Prompt eval time:';
  rsTermBenchmarkPromptEvalRate = 'Prompt eval rate:';
  rsTermBenchmarkGeneratedTokens = 'Generated tokens:';
  rsTermBenchmarkGenerationTime = 'Generation time:';
  rsTermBenchmarkGenerationRate = 'Generation rate:';
  rsTermBenchmarkTotalDuration = 'Total duration:';
  rsTermPullingModel = 'Pulling %s from %s ...';
  rsTermPullNoProgress = 'no progress from server for 60 seconds';
  rsTermPullCancelled = 'pull cancelled: %s';
  rsTermPullComplete = 'pull complete: %s';
  rsTermDeletingModel = 'Deleting %s ...';
  rsTermModelDeleted = 'deleted: %s';
  rsTermUnloadingModel = 'Unloading %s ...';
  rsTermModelUnloaded = 'unloaded: %s';
  rsTermLoadingModel = 'Loading %s into memory ...';
  rsTermModelLoaded = 'loaded: %s';
  rsTermCopyingModel = 'Copying %s to %s ...';
  rsTermModelCopied = 'copied: %s -> %s';
  rsTermCreatingModel = 'Creating %s from %s ...';
  rsTermCannotReadFile = 'cannot read %s';
  rsTermModelCreated = 'created: %s';
  rsTermOllamaVersion = 'ollama version: %s';
  rsTermModelsRefreshHint = 'tip: models always refreshes from %s';
  rsTermScriptFileNotFound = 'Script file not found: %s';
  rsTermUnsupportedShellPrefix = 'Shell prefix "%s" is not supported on this platform';
  rsTermModelDisabled = 'Model is disabled. Please check the config.';
  rsTermCancelling = '[cancelling...]';
  rsTermTimeout = '[timeout]';
  rsTermInterrupted = '^C (interrupted)';
  rsTermOutputTruncated = '[output truncated at %d bytes]';
  rsTermNoAgentAttached = 'no agent attached';
  rsTermAgentManagerMissing = 'agent has no OllamaManager';
  rsTermAvailableSkills = 'Available Skills:';
  rsTermBatchInputUnavailable = 'Interactive input is unavailable in batch mode';
  rsTermBatchScriptsUnsupported = 'Windows batch scripts are not supported on this platform: %s';
  rsTermScriptExtensionUnsupported = 'Unsupported script extension: %s';
  rsTermAgentMaxStepsReached = 'Maximum agent steps reached';
  rsTermAgentExecutionFailed = 'Agent execution failed';
  rsTermEmptyResponseFromModel = 'empty response from model';
  rsTermMaxStepsReachedBadge = 'max steps reached';
  rsTermAgentNotConfigured = 'agent not configured: %s';
  rsTermPlanGoal = 'goal: ';
  rsTermToolArguments = 'Arguments:';
  rsTermShellHistoryErrorHint = '(some of the commands above produced error output)';
  rsTermDays = '%d days';
  rsTermHours = '%d hours';
  rsTermMinutes = '%d minutes';
  rsTermSeconds = '%d seconds';

  { AgentTools }
  rsToolTypeDirectory = 'Type: Directory';
  rsToolTypeFile = 'Type: File';
  rsToolSize = 'Size: %s bytes';
  rsToolLineCount = 'Lines: %s';
  rsToolModified = 'Modified: %s';
  rsToolSearch = 'Search: %s';
  rsToolSkillSearchHeader = 'SKILL SEARCH';
  rsToolQuery = 'Query: %s';
  rsToolFound = 'Found: %d';
  rsToolSkillId = '  ID: %s';
  rsToolSkillSource = '  Source: %s';
  rsToolSkillInstalls = '  Installs: %d';
  rsToolNoSkillsFound = 'No skills found.';
  rsToolInstalledSkill = 'Installed skill: %s';
  rsToolSkill = 'Skill: %s/%s';
  rsToolPreviewLimit = ' [limit %s bytes reached]';

  { AgentConfig }
  // Property descriptions
  rsAgentConfig_PropBaseUrlDesc = 'Ollama server URL (example: http://localhost:11434)';
  rsAgentConfig_PropKeepAliveDesc = 'How long to keep model loaded, -1 forever, 0 unload';
  rsAgentConfig_PropConnectionTimeoutDesc = 'Connection timeout in ms';
  rsAgentConfig_PropRequestTimeoutDesc = 'OllamaManager default request timeout in ms';
  rsAgentConfig_PropPullTimeoutDesc = 'Pull operation timeout in ms, 0 means no limit';
  rsAgentConfig_PropModelTimeoutDesc = 'Model load and unload timeout in ms';
  rsAgentConfig_PropNumCtxDesc = 'Context window override, 0 means use model default';
  rsAgentConfig_PropActiveDesc = 'Enable background refresh and connection';
  rsAgentConfig_PropModelDesc = 'Ollama model name (example: flint:40b)';
  rsAgentConfig_PropSystemPromptDesc = 'System message, use "set systemprompt from <file>" for multiline';
  rsAgentConfig_PropDefaultProjectDesc = 'Project to open at startup. If empty, the last active project is used';
  rsAgentConfig_PropDefaultChatDesc = 'Chat to open at startup. If empty, the default startup behavior is used';

  rsAgentConfig_BehDefaultProjectEmpty = 'An empty value opens the last active project';
  rsAgentConfig_BehDefaultProjectSelect = 'A project name selects that project instead of the last active one';
  rsAgentConfig_BehDefaultProjectMissing = 'If the specified project does not exist, the last active project is used';

  rsAgentConfig_BehDefaultChatEmpty = 'An empty value preserves the default chat selection behavior';
  rsAgentConfig_BehDefaultChatSelect = 'A chat name selects that chat in the selected project';
  rsAgentConfig_BehDefaultChatMissing = 'If the specified chat does not exist, the last active chat is restored';
  rsAgentConfig_BehDefaultChatRestore = 'The --restore command-line option also restores the last active chat';
  rsAgentConfig_PropMaxStepsDesc = 'Maximum iterations per run, 0 for unlimited';
  rsAgentConfig_PropMaxPlanRequestsDesc = 'Maximum model requests in planning mode, 0 for unlimited';
  rsAgentConfig_PropStreamingDesc = 'Stream content and thinking in real time';
  rsAgentConfig_PropThinkDesc = 'Model thinking mode: default, on, off, low, medium, high';
  rsAgentConfig_PropToolsDesc = 'Comma separated: filetools, exec, git, interactive, finish, web, plan, all, none';
  rsAgentConfig_PropRootPathDesc = 'Sandbox directory for file tools';
  rsAgentConfig_PropKeepHistoryDesc = 'Persist messages between runs';
  rsAgentConfig_PropLogDesc = 'Log every step to stderr';
  rsAgentConfig_PropLogToolResultDesc = 'Log tool results';
  rsAgentConfig_PropLoadAgentsMdDesc = 'Load AGENTS.md instructions';
  rsAgentConfig_PropAgentsFileNameDesc = 'Instructions file name';
  rsAgentConfig_PropAllowAccessToSystemDesc = 'Allow file access outside RootPath';
  rsAgentConfig_PropBlockSensitiveFilesDesc = 'Block access to sensitive files';
  rsAgentConfig_PropExecCommandTimeoutDesc = 'Shell command timeout in ms, 0 means no limit';
  rsAgentConfig_PropMaxToolOutputBytesDesc = 'Maximum output size of any tool in bytes, default 65536, hard limit 16 MB';
  rsAgentConfig_PropPreviewLimitDesc = 'Maximum tool preview length, 0 means unlimited';
  rsAgentConfig_PropWebSearchUrlDesc = 'URL template for web_search, use {query} placeholder';
  rsAgentConfig_PropWebUserAgentDesc = 'User-Agent header for web requests';
  rsAgentConfig_PropWebTimeoutDesc = 'Timeout for web requests in ms';
  rsAgentConfig_PropWebMaxBytesDesc = 'Maximum response body size for web tools';
  rsAgentConfig_PropWebStripHtmlDesc = 'Strip HTML tags from web responses';
  rsAgentConfig_PropWebBlockLocalhostDesc = 'Block localhost in web tools';
  rsAgentConfig_PropWebBlockPrivateIPsDesc = 'Block private IPs in web tools';
  rsAgentConfig_PropWebAllowedHostsDesc = 'Comma separated host whitelist, empty or "none" allows any host';
  rsAgentConfig_PropSkillsSearchUrlDesc = 'URL template for skill search';
  rsAgentConfig_PropSkillsDownloadUrlDesc = 'URL template for skill download';
  rsAgentConfig_PropSkillsUserAgentDesc = 'User-Agent header for skills requests';
  rsAgentConfig_PropSkillsTimeoutDesc = 'Timeout for skills requests in ms';
  rsAgentConfig_PropSkillsMaxBytesDesc = 'Maximum HTTP response size for skills';
  rsAgentConfig_PropSkillsSearchLimitDesc = 'Maximum number of skill search results';
  rsAgentConfig_PropSkillsDetailedSearchDesc = 'Fetch skill descriptions during search';

  // Generic error patterns
  rsAgentConfig_ErrBoolValue = '%s must be on/off, true/false, yes/no';
  rsAgentConfig_ErrInt = '%s must be an integer';
  rsAgentConfig_ErrNonNegInt = '%s must be a non-negative integer';
  rsAgentConfig_ErrPosInt = '%s must be a positive integer';
  rsAgentConfig_ErrUnknownProperty = 'unknown property: %s, use "help" for list';
  rsAgentConfig_ErrPropertyNotReadable = 'property not readable: %s';
  rsAgentConfig_ErrPropertyNotWritable = 'property not writable: %s';
  rsAgentConfig_ErrUnknownTermProperty = 'unknown term property: %s, use "help terminal"';
  rsAgentConfig_ErrNoAgent = 'no agent attached';
  rsAgentConfig_ErrNoOllamaManager = 'agent has no OllamaManager';
  rsAgentConfig_ErrManagerInactive = 'OllamaManager is inactive, enable with "set active on"';
  rsAgentConfig_ErrNoTermManager = 'Terminal manager is not assigned';
  rsAgentConfig_ErrFileNotFound = 'file not found: %s';
  rsAgentConfig_ErrReadError = 'read error: %s';
  rsAgentConfig_ErrBaseUrlEmpty = 'baseurl cannot be empty';
  rsAgentConfig_ErrSystemPromptUsage = 'usage: set systemprompt from <filename>';
  rsAgentConfig_ErrThinkMode = 'think must be default, on, off, low, medium or high';
  rsAgentConfig_ErrAgentsFileNameEmpty = 'agentsfilename cannot be empty';
  rsAgentConfig_ErrMaxToolOutputBytes = 'maxtooloutputbytes must be between 1 and 16777216';
  rsAgentConfig_ErrPreviewLimit = 'previewlimit must be 0 or at least 5';
  rsAgentConfig_ErrSkillsSearchUrl = 'skills.searchurl must contain {query}';
  rsAgentConfig_ErrSkillsDownloadUrl = 'skills.downloadurl must contain {owner}, {repository} and {skill}';
  rsAgentConfig_ErrSkillsSearchLimit = 'skills.searchlimit must be between 1 and 100';
  rsAgentConfig_ErrUnknownTool = 'unknown tool: %s';
  rsAgentConfig_ErrCannotMixNoneAll = 'cannot mix "none" and "all"';
  rsAgentConfig_ErrNoneWithOthers = '"none" cannot be combined with other tools';
  rsAgentConfig_ErrTermPathEmpty = 'term.path cannot be empty';
  rsAgentConfig_ErrTermShellEmpty = 'term.shell cannot be empty';
  rsAgentConfig_ErrTermCursor =
    'term.cursor must be default, blinkingblock, steadyblock, blinkingunderline, steadyunderline, blinkingbar, steadybar or thickunderline';
  rsAgentConfig_ErrTermThickUnderline = 'thickunderline is supported only on Windows';
  rsAgentConfig_ErrTermPreviewReadLimit = 'term.previewreadlimit must be 0 or at least 5';
  rsAgentConfig_ErrTermAgentStatsFormatEmpty = 'term.agentstatsformat cannot be empty';
  rsAgentConfig_ErrTermToolCallEmpty = 'term.toolcall cannot be empty';
  rsAgentConfig_ErrTermThinkingLabelEmpty = 'term.thinkinglabel cannot be empty';
  rsAgentConfig_ErrTermPromptEmpty = 'term.prompt cannot be empty';
  rsAgentConfig_ErrTermColorUsage = 'usage: set term.color <role> [foreground|background] <color>';
  rsAgentConfig_ErrTermColorMarkdownUsage = 'usage: set term.color markdown.<role> <color>';
  rsAgentConfig_ErrTermColorToolOutputUsage = 'usage: set term.color %s [foreground|background] <color>';
  rsAgentConfig_ErrUnknownMarkdownRole = 'unknown Markdown color role: %s';
  rsAgentConfig_ErrUnknownToolOutputRole = 'unknown ToolOutput color role: %s';
  rsAgentConfig_ErrUnknownColorRole = 'unknown color role: %s';
  rsAgentConfig_ErrInvalidColorName = 'invalid color name';
  rsAgentConfig_ErrColorExpectedFgBg = 'expected foreground or background';
  rsAgentConfig_ErrColorNeedsFgBg = 'this color role requires foreground or background';
  rsAgentConfig_ErrUnknownTermColor = 'unknown terminal color: %s';
  rsAgentConfig_ErrModelsTimeout = 'timeout waiting for models list from %s';
  rsAgentConfig_ErrModelsFetch = 'failed to fetch models';

  // Shared display values
  rsAgentConfig_Empty = '(empty)';
  rsAgentConfig_None = '(none)';
  rsAgentConfig_NoAgentAttached = '  (no agent attached)';
  rsAgentConfig_NoOllamaManager = '(no OllamaManager)';
  rsAgentConfig_AnyHost = '(any host)';
  rsAgentConfig_Unlimited = '0 (unlimited)';
  rsAgentConfig_MaxToolOutputBytesValue = '%s bytes (max 16 MB)';
  rsAgentConfig_AllowedHostsMany = '%s hosts, use "get web.allowedhosts" to list';
  rsAgentConfig_PairValue = 'foreground %s, background %s';
  rsAgentConfig_ThinkModeAvailable = ' (available: default, on, off, low, medium, high)';
  rsAgentConfig_CursorAvailableWin =
    ' (available: default, blinkingblock, steadyblock, blinkingunderline, steadyunderline, blinkingbar, steadybar, thickunderline)';
  rsAgentConfig_CursorAvailableUnix =
    ' (available: default, blinkingblock, steadyblock, blinkingunderline, steadyunderline, blinkingbar, steadybar)';
  rsAgentConfig_ConfigColorsHint = '# Enter "config colors" to view terminal colors';
  rsAgentConfig_ModelsHeader = 'Available models (%d) at %s:';
  rsAgentConfig_ModelsNoModels = '  (no models installed)';
  rsAgentConfig_ModelsFooter = 'Use "set model <name>" to switch, * marks current selection';

  // Config section headers
  rsAgentConfig_SectionTerminalColors = 'Terminal colors';
  rsAgentConfig_SectionOllamaSettings = 'Ollama Settings';
  rsAgentConfig_SectionAgentSettings = 'Agent Settings';
  rsAgentConfig_SectionCurrentEnvironment = 'Current Environment';
  rsAgentConfig_SectionWebOptions = 'Web Options';
  rsAgentConfig_SectionSkillsOptions = 'Skills Options';
  rsAgentConfig_SectionTerminal = 'Terminal';

  // Short help
  rsAgentConfig_HelpTitle = 'PlainConsole Help';
  rsAgentConfig_HelpCommands = 'Commands';
  rsAgentConfig_HelpAgent = 'Agent';
  rsAgentConfig_HelpChatsProjects = 'Chats and projects';
  rsAgentConfig_HelpTerminal = 'Terminal';
  rsAgentConfig_HelpSectionHint = 'Type "help <section>" for section documentation.';
  rsAgentConfig_HelpDetailedHint = 'Type "help <command>" for detailed command and setting documentation.';
  rsAgentConfig_HelpCmdCd = 'change working directory';
  rsAgentConfig_HelpCmdPwd = 'show working directory';
  rsAgentConfig_HelpCmdNew = 'create a new chat';
  rsAgentConfig_HelpCmdCls = 'clear the current chat';
  rsAgentConfig_HelpCmdSet = 'change a property';
  rsAgentConfig_HelpCmdGet = 'inspect a property';
  rsAgentConfig_HelpCmdConfig = 'show current settings';
  rsAgentConfig_HelpCmdModels = 'list available models';
  rsAgentConfig_HelpCmdHistory = 'show command history';
  rsAgentConfig_HelpCmdSystemPrompt = 'show generated system prompt';
  rsAgentConfig_HelpCmdExit = 'exit the console';
  rsAgentConfig_HelpAgentProps = 'agent settings and properties';
  rsAgentConfig_HelpModes = 'talk, task, plan and interview modes';
  rsAgentConfig_HelpPlanning = 'execution plan commands';
  rsAgentConfig_HelpTools = 'available tools and permissions';
  rsAgentConfig_HelpSkills = 'Agent Skills management and usage';
  rsAgentConfig_HelpPrompts = 'system, project and chat prompts';
  rsAgentConfig_HelpChats = 'chat management';
  rsAgentConfig_HelpProjects = 'project management';
  rsAgentConfig_HelpTerminalSettings = 'shell and terminal settings';
  rsAgentConfig_HelpColors = 'terminal colors and roles';
  rsAgentConfig_HelpShortcuts = 'keyboard shortcuts';
  rsAgentConfig_HelpOllamaServer = 'server and model management';

  // Help section: agent
  rsAgentConfig_HdrOllama = 'Ollama';
  rsAgentConfig_HdrAgent = 'Agent';
  rsAgentConfig_HdrWeb = 'Web';
  rsAgentConfig_HdrValues = 'Values';
  rsAgentConfig_HdrExamples = 'Examples';
  rsAgentConfig_HelpActive = 'background refresh and connection';
  rsAgentConfig_HelpBaseUrl = 'server URL, e.g. http://localhost:11434';
  rsAgentConfig_HelpKeepAlive = 'keep loaded, -1 forever, 0 unload';
  rsAgentConfig_HelpContext = 'context window in tokens, 0 = Ollama default';
  rsAgentConfig_HelpConnectionTimeout = 'connect timeout ms';
  rsAgentConfig_HelpRequestTimeout = 'default request timeout ms';
  rsAgentConfig_HelpPullTimeout = 'pull timeout ms, 0 = none';
  rsAgentConfig_HelpModelTimeout = 'model load/unload timeout ms';
  rsAgentConfig_HelpModel = 'model name, e.g. flint:40b';
  rsAgentConfig_HelpSystemPrompt = 'message text or "from <file>"';
  rsAgentConfig_HelpMaxSteps = 'iterations per run, 0 = unlimited';
  rsAgentConfig_HelpMaxPlanRequests = 'planning requests, 0 = unlimited';
  rsAgentConfig_HelpStreaming = 'stream content in real time';
  rsAgentConfig_HelpThink = 'default|on|off|low|medium|high';
  rsAgentConfig_HelpTools2 = 'filetools,exec,git,interactive,finish,web,plan';
  rsAgentConfig_HelpRootPath = 'sandbox directory for file tools';
  rsAgentConfig_HelpKeepHistory = 'persist messages between runs';
  rsAgentConfig_HelpLog = 'log every step to stderr';
  rsAgentConfig_HelpLogToolResult = 'log tool results';
  rsAgentConfig_HelpLoadAgentsMd = 'load AGENTS.md instructions';
  rsAgentConfig_HelpAgentsFileName = 'instructions file name';
  rsAgentConfig_HelpAllowAccessToSystem = 'allow access outside RootPath';
  rsAgentConfig_HelpBlockSensitiveFiles = 'block sensitive files';
  rsAgentConfig_HelpExecCommandTimeout = 'command timeout ms, 0 = unlimited';
  rsAgentConfig_HelpMaxToolOutputBytes = 'maximum tool output size, default 65536, max 16 MB';
  rsAgentConfig_HelpPreviewLimit = 'maximum preview length, 0 = unlimited';
  rsAgentConfig_HelpWebSearchUrl = 'template, {query} placeholder';
  rsAgentConfig_HelpWebUserAgent = 'User-Agent header';
  rsAgentConfig_HelpWebTimeout = 'request timeout ms';
  rsAgentConfig_HelpWebMaxBytes = 'response body cap';
  rsAgentConfig_HelpWebStripHtml = 'strip HTML tags';
  rsAgentConfig_HelpWebBlockLocalhost = 'block localhost';
  rsAgentConfig_HelpWebBlockPrivateIPs = 'block private IPv4';
  rsAgentConfig_HelpWebAllowedHosts = 'whitelist, "none" = any';
  rsAgentConfig_HelpBooleanValues = 'on off true false yes no 1 0';
  rsAgentConfig_HelpListValues = 'comma separated, "none" clears';
  rsAgentConfig_HelpTextValues = 'single line, or "from <file>"';
  rsAgentConfig_HelpRuntimeValues = 'context and active are not saved';

  // Help section: modes
  rsAgentConfig_HdrModes = 'Agent modes';
  rsAgentConfig_HdrCommands = 'Commands';
  rsAgentConfig_HdrModeBehavior = 'Mode behavior';
  rsAgentConfig_ModeTalkDesc = 'answer questions and discuss without autonomous execution';
  rsAgentConfig_ModeTaskDesc = 'execute tasks using available tools';
  rsAgentConfig_ModePlanDesc = 'create and follow a structured execution plan';
  rsAgentConfig_ModeInterviewDesc = 'collect requirements through questions, then execute the task';
  rsAgentConfig_ModeGetMode = 'show the current agent mode';
  rsAgentConfig_ModeSetMode = 'change mode: talk, task, plan or interview';
  rsAgentConfig_ModeCycle = 'cycle through available modes';
  rsAgentConfig_ModeTalkBehavior = 'focuses on conversation and explanations';
  rsAgentConfig_ModeTaskBehavior = 'can inspect files, execute commands and use tools';
  rsAgentConfig_ModePlanBehavior = 'organizes work into steps and tracks progress';
  rsAgentConfig_ModeInterviewBehavior = 'asks planned questions one by one before executing the task';

  // Help section: planning
  rsAgentConfig_HdrPlanning = 'Planning';
  rsAgentConfig_HdrPlanFormat = 'Plan format';
  rsAgentConfig_HdrRelatedSettings = 'Related settings';
  rsAgentConfig_PlanGet = 'show the current execution plan';
  rsAgentConfig_PlanClear = 'clear the current execution plan';
  rsAgentConfig_PlanCreate = 'create or replace the execution plan';
  rsAgentConfig_PlanFormatLine = 'each line represents a plan step';
  rsAgentConfig_PlanFormatIndent = 'use two spaces for substeps';
  rsAgentConfig_PlanFormatSet = 'send the complete plan as part of the command';
  rsAgentConfig_PlanMaxRequests = 'maximum model requests in planning mode';
  rsAgentConfig_PlanTools = 'planning must be enabled in the tool feature set';

  // Help section: tools
  rsAgentConfig_HdrAgentTools = 'Agent tools';
  rsAgentConfig_HdrToolConfig = 'Tool configuration';
  rsAgentConfig_ToolFileToolsDesc = 'read, write and manage files';
  rsAgentConfig_ToolExecDesc = 'execute shell commands';
  rsAgentConfig_ToolGitDesc = 'work with Git repositories';
  rsAgentConfig_ToolInteractiveDesc = 'ask the user for input';
  rsAgentConfig_ToolFinishDesc = 'finish the current task';
  rsAgentConfig_ToolWebDesc = 'search and retrieve web content';
  rsAgentConfig_ToolSkillsDesc = 'search, install and load Agent Skills';
  rsAgentConfig_ToolPlanDesc = 'create and manage execution plans';
  rsAgentConfig_ToolGet = 'show enabled tools';
  rsAgentConfig_ToolSet = 'enable selected tools';
  rsAgentConfig_ToolSetAll = 'enable all available tools';
  rsAgentConfig_ToolSetNone = 'disable all tools';

  // Help section: skills
  rsAgentConfig_HdrAgentSkills = 'Agent Skills';
  rsAgentConfig_HdrSkillsOptions = 'Skills Options';
  rsAgentConfig_HdrBehavior = 'Behavior';
  rsAgentConfig_SkillSkillsPath = 'directory containing installed skills';
  rsAgentConfig_SkillSkillMd = 'skill instructions and metadata';
  rsAgentConfig_SkillReferences = 'additional skill documentation';
  rsAgentConfig_SkillScripts = 'optional skill scripts, never executed automatically';
  rsAgentConfig_SkillCmdList = 'list installed skills';
  rsAgentConfig_SkillCmdNew = 'create a skill from text or a file';
  rsAgentConfig_SkillCmdGet = 'list skills or display instructions';
  rsAgentConfig_SkillCmdSet = 'replace SKILL.md';
  rsAgentConfig_SkillCmdRemove = 'remove an installed skill';
  rsAgentConfig_SkillCmdSearch = 'search configured web source';
  rsAgentConfig_SkillCmdFetch = 'download and install a skill';
  rsAgentConfig_SkillToolSearch = 'search configured web source';
  rsAgentConfig_SkillToolFetch = 'download and install a skill';
  rsAgentConfig_SkillToolLoad = 'load SKILL.md or an additional resource';
  rsAgentConfig_SkillBehLoaded = 'Skills are loaded on demand.';
  rsAgentConfig_SkillBehPrompt = 'Only names and descriptions are included.';
  rsAgentConfig_SkillBehLoad = 'Full instructions are loaded through load_skill.';
  rsAgentConfig_SkillBehSecurity = 'Skills cannot grant tool permissions.';
  rsAgentConfig_SkillBehScripts = 'Downloaded scripts are never executed automatically.';
  rsAgentConfig_SkillOptSearchUrl = 'Search URL template, requires {query} and supports {limit}';
  rsAgentConfig_SkillOptDownloadUrl = 'Download URL template, requires {owner}, {repository}, {skill}';
  rsAgentConfig_SkillOptUserAgent = 'HTTP User-Agent';
  rsAgentConfig_SkillOptTimeout = 'HTTP timeout in milliseconds';
  rsAgentConfig_SkillOptMaxBytes = 'Maximum HTTP response size in bytes';
  rsAgentConfig_SkillOptSearchLimit = 'Maximum search results, 1 to 100';
  rsAgentConfig_SkillOptDetailedSearch = 'Fetch descriptions during search';

  // Help section: prompts
  rsAgentConfig_HdrPrompts = 'Prompts';
  rsAgentConfig_HdrPromptComposition = 'Prompt composition';
  rsAgentConfig_PromptShowSystem = 'show the complete generated system prompt';
  rsAgentConfig_PromptSetSystem = 'change the system prompt';
  rsAgentConfig_PromptSetSystemFrom = 'load system prompt from a file';
  rsAgentConfig_PromptSetProject = 'set project-specific instructions';
  rsAgentConfig_PromptGetProject = 'show project instructions';
  rsAgentConfig_PromptSetChat = 'set chat-specific instructions';
  rsAgentConfig_PromptGetChat = 'show chat instructions';
  rsAgentConfig_PromptCompSystem = 'base instructions for the agent';
  rsAgentConfig_PromptCompProject = 'instructions for the current project';
  rsAgentConfig_PromptCompChat = 'instructions for the current chat';

  // Help section: chats
  rsAgentConfig_HdrChats = 'Chats';
  rsAgentConfig_HdrChatInstructions = 'Chat instructions';
  rsAgentConfig_HdrKeyboardShortcuts = 'Keyboard shortcuts';
  rsAgentConfig_ChatNew = 'create a new chat';
  rsAgentConfig_ChatList = 'list all chats, * marks active';
  rsAgentConfig_ChatSwitch = 'switch to a chat by name';
  rsAgentConfig_ChatRename = 'rename the active chat';
  rsAgentConfig_ChatName = 'show active chat name';
  rsAgentConfig_ChatRemove = 'remove a chat';
  rsAgentConfig_ChatClear = 'clear the current chat';
  rsAgentConfig_ChatSetPrompt = 'set additional chat instructions';
  rsAgentConfig_ChatGetPrompt = 'show additional chat instructions';
  rsAgentConfig_ScNewChat = 'start a new chat';
  rsAgentConfig_ScSwitchChat = 'switch between chats';
  rsAgentConfig_ScDeleteChat = 'delete the active chat';
  rsAgentConfig_ScClearChat = 'clear the current chat';
  rsAgentConfig_ScRemoveLast = 'remove the last input and result';
  rsAgentConfig_ScNavigateUser = 'navigate between user messages';

  // Help section: projects
  rsAgentConfig_HdrProjects = 'Projects';
  rsAgentConfig_HdrProjectInstructions = 'Project instructions';
  rsAgentConfig_ProjNew = 'create a project and switch to it';
  rsAgentConfig_ProjSwitch = 'switch to an existing project';
  rsAgentConfig_ProjList = 'list all projects, * marks current';
  rsAgentConfig_ProjRename = 'rename the current project';
  rsAgentConfig_ProjRemove = 'remove a project and its chats';
  rsAgentConfig_ProjSetPrompt = 'set additional project instructions';
  rsAgentConfig_ProjGetPrompt = 'show additional project instructions';

  // Help section: terminal
  rsAgentConfig_HdrTerminalSettings = 'Terminal settings';
  rsAgentConfig_HdrTerminalTemplates = 'Terminal templates';
  rsAgentConfig_HdrPrefixes = 'Prefixes';
  rsAgentConfig_TermPath = 'working directory';
  rsAgentConfig_TermShell = 'shell executable, can switch with # (PowerShell), @ (CMD), % (Bash)';
  rsAgentConfig_TermShowThinking = 'on|off, show agent reasoning text';
  rsAgentConfig_TermKeepScroll = 'on|off, preserve viewport while generating output';
  rsAgentConfig_TermShowAgentStats = 'on|off, show final agent run statistics';
  rsAgentConfig_TermShowToolOutput = 'on|off, show detailed tool arguments and results';
  rsAgentConfig_TermShowToolWrite = 'on|off, show file content changes made by write tools';
  rsAgentConfig_TermShowToolRead = 'on|off, show content read by file tools';
  rsAgentConfig_TermPreviewReadLimit = 'maximum Read tool preview length, 0 = unlimited';
  rsAgentConfig_TermAgentStatsFormat = 'completion statistics template, supports placeholders';
  rsAgentConfig_TermToolCall = 'tool call template, supports placeholders';
  rsAgentConfig_TermThinkingLabel = 'plain text displayed before thinking';
  rsAgentConfig_TermPrompt = 'command prompt template, supports placeholders';
  rsAgentConfig_TermCommandTimeout = 'ms, user command timeout, 0 = none';
  rsAgentConfig_TplToolCallJson = '    Also supports JSON argument field placeholders';
  rsAgentConfig_TplThinkingLabel = '    plain text, no placeholders';
  rsAgentConfig_TplEscDelay = '    ms, double Esc delay to cancel, 0 = immediate cancel';
  rsAgentConfig_PrefixForceShell = 'force execution in the currently selected shell';
  rsAgentConfig_PrefixForceCmd = 'force execution in CMD (Windows)';
  rsAgentConfig_PrefixForcePwsh = 'force execution in PowerShell';
  rsAgentConfig_PrefixForceBash = 'force execution in Bash';
  rsAgentConfig_PrefixForceAgent = 'force an agent query instead of shell execution';

  // Help section: colors
  rsAgentConfig_HdrColors = 'Colors';
  rsAgentConfig_ColorUsage = '<role> [foreground|background] <color>';
  rsAgentConfig_ColorShowScheme = 'show the current color scheme';
  rsAgentConfig_ColorDefaultText = 'regular terminal output';
  rsAgentConfig_ColorThinkingText = 'agent thinking text';
  rsAgentConfig_ColorPlanBadge = 'execution plan status badge';
  rsAgentConfig_ColorPlanText = 'active and pending plan steps';
  rsAgentConfig_ColorPlanCompleted = 'completed plan steps';
  rsAgentConfig_ColorWelcomeBadge = 'welcome banner';
  rsAgentConfig_ColorThinkingBadge = 'thinking label';
  rsAgentConfig_ColorErrorBadge = 'error messages';
  rsAgentConfig_ColorWarnBadge = 'warning messages';
  rsAgentConfig_ColorAgentDoneBadge = 'successful agent completion statistics';
  rsAgentConfig_ColorPromptInput = 'user prompt and input';
  rsAgentConfig_ColorLog = 'agent log messages';
  rsAgentConfig_ColorToolOutputBadge = 'tool call label';
  rsAgentConfig_ColorToolOutputReadOp = 'READ and EXEC operation labels';
  rsAgentConfig_ColorToolOutputWriteOp = 'WRITE operation labels';
  rsAgentConfig_ColorToolOutputKey = 'JSON property names';
  rsAgentConfig_ColorToolOutputValue = 'numeric and boolean values';
  rsAgentConfig_ColorToolOutputStringValue = 'string values';
  rsAgentConfig_ColorToolOutputContent = 'text content and code';
  rsAgentConfig_ColorToolOutputPreviewAdded = 'added lines and their background';
  rsAgentConfig_ColorToolOutputPreviewRemoved = 'removed lines and their background';
  rsAgentConfig_ColorToolOutputPreviewLineNumber = 'preview line numbers';
  rsAgentConfig_ColorToolOutputPreviewAddedMarker = 'added line markers';
  rsAgentConfig_ColorToolOutputPreviewRemovedMarker = 'removed line markers';
  rsAgentConfig_ColorToolOutputPreviewText = 'unchanged preview context lines';
  rsAgentConfig_ColorMdMarker = 'Markdown delimiters';
  rsAgentConfig_ColorMdBold = 'bold text';
  rsAgentConfig_ColorMdItalic = 'italic text';
  rsAgentConfig_ColorMdStrikethrough = 'strikethrough text';
  rsAgentConfig_ColorMdInlineCode = 'inline code';
  rsAgentConfig_ColorMdFencedCode = 'fenced code block text';
  rsAgentConfig_ColorMdHighlight = 'highlighted text';
  rsAgentConfig_ColorMdHeading = 'heading text';
  rsAgentConfig_ColorMdQuote = 'blockquote text';
  rsAgentConfig_ColorMdListMarker = 'list markers';
  rsAgentConfig_ColorMdLinkText = 'Markdown link text and square brackets';
  rsAgentConfig_ColorMdLinkUrl = 'Markdown link URL and parentheses';
  rsAgentConfig_ColorDefaultSingle = 'defaulttext and thinkingtext use a single color';
  rsAgentConfig_ColorOthersPair = 'other roles support foreground and background';

  // Help section: shortcuts
  rsAgentConfig_HdrInput = 'Input';
  rsAgentConfig_HdrChatsAndModes = 'Chats and modes';
  rsAgentConfig_HdrHistory = 'History';
  rsAgentConfig_HdrOutputNav = 'Output navigation';
  rsAgentConfig_HdrEscapeBehavior = 'Escape behavior';
  rsAgentConfig_ScSubmit = 'submit input';
  rsAgentConfig_ScNewLine = 'insert a new line';
  rsAgentConfig_ScSelectOrCopy = 'select input or copy chat when empty';
  rsAgentConfig_ScCopyOrCancel = 'copy selection or cancel current input';
  rsAgentConfig_ScCut = 'cut selected text to clipboard';
  rsAgentConfig_ScPaste = 'paste from clipboard';
  rsAgentConfig_ScRemoveLastMsg = 'remove the last message and its displayed result';
  rsAgentConfig_ScMoveCursor = 'move cursor';
  rsAgentConfig_ScSelectText = 'select text';
  rsAgentConfig_ScMoveVertical = 'move vertically or navigate history';
  rsAgentConfig_ScHomeEnd = 'move to the start or end of the current logical line';
  rsAgentConfig_ScCtrlHomeEnd = 'move the input cursor to the beginning or end of the input';
  rsAgentConfig_ScEscape = 'clear non-empty input';
  rsAgentConfig_ScMoveChat = 'move the active chat in the chat list';
  rsAgentConfig_ScDeleteChatConfirm = 'delete the active chat after confirmation';
  rsAgentConfig_ScCycleModes = 'cycle through available agent modes';
  rsAgentConfig_ScToggleArchive = 'toggle archive status of the active chat';
  rsAgentConfig_ScHistoryNav = 'navigate command history';
  rsAgentConfig_ScHistoryFirstLast = 'select the first or last history entry';
  rsAgentConfig_ScHistoryDelete = 'delete the currently selected terminal history entry';
  rsAgentConfig_ScScrollPage = 'scroll output by one step';
  rsAgentConfig_ScScrollBig = 'scroll output by a larger step';
  rsAgentConfig_ScEscEscExit = 'exit when the prompt is empty; cancel ask_user when a question is active';
  rsAgentConfig_ScEscDelay = 'sets the maximum delay between the two Escape presses';
  rsAgentConfig_ScAskUserIgnore = 'some shortcuts are ignored while user input is active';

  // Help section: prefixes
  rsAgentConfig_HdrCommandPrefixes = 'Command prefixes';
  rsAgentConfig_HdrShellSwitching = 'Shell switching';
  rsAgentConfig_HdrPromptSymbol = 'Prompt symbol';
  rsAgentConfig_HdrNotes = 'Notes';
  rsAgentConfig_PrefixShellSwitchHelp = 'Enter only the prefix to change the active shell.';
  rsAgentConfig_PrefixShellConfirm = 'The terminal confirms the selected executable.';
  rsAgentConfig_PrefixShellSupported = 'Switching is available only for supported shells.';
  rsAgentConfig_PrefixShellSymbol = 'shows the symbol of the active shell';
  rsAgentConfig_PrefixShellUnknown = 'unknown or unsupported shell';
  rsAgentConfig_PrefixNoteAuto = 'Without a prefix, input is classified automatically.';
  rsAgentConfig_PrefixNoteStrip = 'Prefixes are stripped before command execution.';
  rsAgentConfig_PrefixNoteCmdPwsh = 'CMD and PowerShell are available on Windows.';
  rsAgentConfig_PrefixNoteBash = 'Bash is available on Windows and Unix-like systems.';

  // Unknown help section
  rsAgentConfig_HelpUnknownSection = 'Unknown help section: %s';
  rsAgentConfig_HelpAvailableSections = 'Available sections:';
  rsAgentConfig_HelpAvailableList1 = '  agent, modes, planning, tools, prompts';
  rsAgentConfig_HelpAvailableList2 = '  chats, projects, terminal, colors, shortcuts';
  rsAgentConfig_HelpAvailableList3 = '  prefixes';

  // Detailed help labels
  rsAgentConfig_LblDescription = 'Description';
  rsAgentConfig_LblUsage = 'Usage';
  rsAgentConfig_LblValue = 'Value';
  rsAgentConfig_LblType = 'Type';
  rsAgentConfig_LblAliases = 'Aliases';
  rsAgentConfig_LblValues = 'Values';
  rsAgentConfig_LblSecurity = 'Security';
  rsAgentConfig_LblTemplate = 'Template';
  rsAgentConfig_LblGeneralStats = 'General statistics';
  rsAgentConfig_LblTokenStats = 'Token statistics';
  rsAgentConfig_LblTimingStats = 'Timing statistics';
  rsAgentConfig_LblPerformance = 'Performance';
  rsAgentConfig_LblFormattingDetails = 'Formatting details';
  rsAgentConfig_LblStandardPlaceholders = 'Standard placeholders';
  rsAgentConfig_LblJsonArgPlaceholders = 'JSON argument placeholders';
  rsAgentConfig_LblSpecialBehavior = 'Special behavior';
  rsAgentConfig_LblPlaceholders = 'Placeholders';
  rsAgentConfig_LblAcceptedValues = 'Accepted values';
  rsAgentConfig_LblFileInput = 'File input';
  rsAgentConfig_LblBehavior = 'Behavior';
  rsAgentConfig_LblArguments = 'Arguments';
  rsAgentConfig_LblColorNames = 'Color names';
  rsAgentConfig_LblColorRoles = 'Color roles';
  rsAgentConfig_LblSubcommands = 'Subcommands';
  rsAgentConfig_LblBenchmark = 'Benchmark';
  rsAgentConfig_LblKeyboardBehavior = 'Keyboard behavior';
  rsAgentConfig_LblSupportedSpecialNames = 'Supported special names';
  rsAgentConfig_LblValueFormats = 'Value formats';

  // Detailed help value types
  rsAgentConfig_TypeString = 'String';
  rsAgentConfig_TypeInteger = 'Integer';
  rsAgentConfig_TypeBoolean = 'Boolean';
  rsAgentConfig_TypeFeatureSet = 'Comma-separated feature list';
  rsAgentConfig_TypeText = 'Text';
  rsAgentConfig_TypeHostList = 'Comma-separated host list';
  rsAgentConfig_TypeThinkMode = 'Thinking mode';
  rsAgentConfig_TypeDirPath = 'Directory path';
  rsAgentConfig_TypeExecPath = 'Executable path or command name';
  rsAgentConfig_TypeNonNegInt = 'Non-negative integer';
  rsAgentConfig_TypeNonNegIntMs = 'Non-negative integer, milliseconds';
  rsAgentConfig_TypeCursorStyle = 'Cursor style';
  rsAgentConfig_TypeNonEmptyText = 'Non-empty text';
  rsAgentConfig_TypeBool = 'Boolean';

  // Detailed help behavior notes
  rsAgentConfig_BehRuntimeOnly = '  Runtime-only setting: this value is not stored in the settings file.';
  rsAgentConfig_BehPersistent = '  Persistent setting: this value is part of the agent configuration.';
  rsAgentConfig_BehToolsAllNone = '  all enables every feature; none disables all features.';
  rsAgentConfig_BehThinkDefault = 'Use the model/server default.';
  rsAgentConfig_BehThinkOn = 'Enable model thinking.';
  rsAgentConfig_BehThinkOff = 'Disable model thinking.';
  rsAgentConfig_BehThinkLevel = 'Request the corresponding thinking level.';
  rsAgentConfig_BehSystemPromptFile = '  Use set systemprompt from <file> to load multiline text.';
  rsAgentConfig_BehSystemPromptUtf8 = '  The file is read as UTF-8 text.';
  rsAgentConfig_BehNumCtxZero = '  Zero means use the model context default.';
  rsAgentConfig_BehNumCtxRuntime = '  This is a runtime OllamaManager setting.';
  rsAgentConfig_BehNumCtxCommand = '  Use ollama context for the dedicated command interface.';
  rsAgentConfig_BehKeepAliveIndef = 'Keep the model loaded indefinitely.';
  rsAgentConfig_BehKeepAliveUnload = 'Unload the model after the request.';
  rsAgentConfig_BehKeepAliveDuration = 'Keep the model loaded for the specified duration.';
  rsAgentConfig_BehMaxStepsLimit = '  Limits agent execution iterations in a run.';
  rsAgentConfig_BehMaxStepsZero = '  Zero means unlimited iterations.';
  rsAgentConfig_BehMaxPlanLimit = '  Limits model requests used during planning.';
  rsAgentConfig_BehMaxPlanZero = '  Zero means unlimited planning requests.';
  rsAgentConfig_BehBlockSensitive = '  Enables sensitive-file access restrictions in file tools.';
  rsAgentConfig_BehBlockSeparate = '  This is separate from AllowAccessToSystem, which controls access outside RootPath.';
  rsAgentConfig_BehAllowAccess = '  Controls whether file tools may access paths outside RootPath.';
  rsAgentConfig_BehAllowNoBlock = '  This does not disable sensitive-file protection.';
  rsAgentConfig_BehWebSearchQuery = 'Search query inserted into the URL template.';
  rsAgentConfig_BehAllowedHostsList = '  A comma-separated list of permitted hosts.';
  rsAgentConfig_BehAllowedHostsEmpty = '  Empty or none allows any host, subject to the other web security checks.';
  rsAgentConfig_BehTermPath = 'Working directory used by the terminal for external commands. ' +
    'The agent working directory is synchronized when appropriate.';
  rsAgentConfig_BehTermPathMustExist = 'The directory must exist. An empty value is rejected.';
  rsAgentConfig_BehTermShell =
    'Executable used to run external terminal commands. This can be CMD, PowerShell, Bash or another compatible shell.';
  rsAgentConfig_BehTermShellNoEmpty = 'The value cannot be empty. Changing the shell does not execute a command.';
  rsAgentConfig_BehTermShowThinking = 'Controls whether the model reasoning text is displayed in the terminal. ' +
    'When disabled, the ThinkingLabel is still displayed, but reasoning content is suppressed.';
  rsAgentConfig_BehTermShowThinkingBool = 'Accepted values: on, off, true, false, yes, no, 1 and 0.';
  rsAgentConfig_BehTermKeepScroll =
    'Controls whether terminal output preserves the current viewport position while new output is generated.';
  rsAgentConfig_BehTermKeepScrollDetail =
    'When enabled, output does not forcibly return the viewport to the bottom. When disabled, normal automatic scrolling is used.';
  rsAgentConfig_BehTermShowAgentStats = 'Controls the display of the final statistics line after an agent run.';
  rsAgentConfig_BehTermShowAgentStatsDetail =
    'Disabling this option hides the statistics line. It does not disable collection of agent statistics.';
  rsAgentConfig_BehTermShowToolOutput = 'Controls the display of detailed tool arguments and tool results.';
  rsAgentConfig_BehTermShowToolOutputDetail =
    'This setting is independent of the read and write preview settings. Tool errors can have separate visibility rules.';
  rsAgentConfig_BehTermShowToolRead = 'Controls previews of content read by file and related tools.';
  rsAgentConfig_BehTermShowToolReadDetail =
    'The PreviewReadLimit setting controls the maximum preview length. Tool errors are handled separately from ordinary previews.';
  rsAgentConfig_BehTermShowToolWrite = 'Controls previews of changes made by file-writing and file-management tools.';
  rsAgentConfig_BehTermShowToolWriteDetail =
    'This includes file modifications, creation, deletion, copying, moving and patch operations. Tool errors are handled separately.';
  rsAgentConfig_BehTermPreviewReadLimit = 'Maximum length of content displayed in read-tool previews.';
  rsAgentConfig_BehTermPreviewReadLimitDetail = 'Zero means unlimited. Positive values below 5 are rejected.';
  rsAgentConfig_BehTermAgentStatsFormat = '  Defines the template used for the final agent completion statistics line.';
  rsAgentConfig_BehTermAgentStatsFormatDetail = '  Placeholders are replaced with statistics collected during the current run.';
  rsAgentConfig_BehTermToolCall = '  Defines the layout used to display an agent tool call.';
  rsAgentConfig_BehTermToolCallDetail = '  The template is processed line by line.';
  rsAgentConfig_BehTermThinkingLabel = 'Plain text printed before the model thinking section.';
  rsAgentConfig_BehTermThinkingLabelDetail = 'This property does not expand placeholders. It cannot be empty.';
  rsAgentConfig_BehTermPrompt = '  Defines the command prompt displayed before terminal input.';
  rsAgentConfig_BehTermPromptDetail = '  Path delimiters in the template are normalized to the current operating system.';
  rsAgentConfig_BehTermCommandTimeout = 'Maximum execution time for commands entered directly into the terminal.';
  rsAgentConfig_BehTermCommandTimeoutDetail = 'Zero disables the timeout. This setting applies to user-entered shell commands.';
  rsAgentConfig_BehTermEscDelay = 'Time window in milliseconds for the second Escape press.';
  rsAgentConfig_BehTermEscDelayDetail =
    'On Windows, this controls double-Esc exit and ask_user cancellation. Zero disables the confirmation window.';
  rsAgentConfig_BehTermEscExit = '  With an empty prompt, press Esc twice within this delay to exit.';
  rsAgentConfig_BehTermEscAsk = '  During ask_user, press Esc twice within this delay to cancel the question.';
  rsAgentConfig_BehTermEscClear = '  If the prompt contains text, the first Esc clears the input instead.';
  rsAgentConfig_BehTermEscWindows = '  Keyboard handling is available in the Windows interactive console.';
  rsAgentConfig_BehTermCursor = 'Controls the terminal cursor appearance.';
  rsAgentConfig_BehTermCursorDetail =
    'Supported values: default, blinkingblock, steadyblock, blinkingunderline, steadyunderline, blinkingbar and steadybar. ' +
    'Thickunderline is additionally supported on Windows only.';
  rsAgentConfig_BehTermColor = '  Changes the terminal color scheme.';
  rsAgentConfig_BehTermColorNotes1 = '  Markdown roles accept a single foreground color.';
  rsAgentConfig_BehTermColorNotes2 = '  Some ToolOutput roles also accept a foreground/background pair.';
  rsAgentConfig_BehTermColorNotes3 = '  Not every role supports both foreground and background.';
  rsAgentConfig_BehOllamaContext = '  Displays or changes the context window override used by Ollama.';
  rsAgentConfig_BehOllamaContextZero = '  A value of zero restores the Ollama model default.';
  rsAgentConfig_BehOllamaContextPositive = '  A positive value sets OllamaManager.NumCtx and updates the agent context total.';
  rsAgentConfig_BehOllamaContextInvalid = '  Negative values and invalid integers are rejected.';
  rsAgentConfig_BehOllamaContextNoArg = '  Without an argument, displays the current num_ctx value.';
  rsAgentConfig_BehOllamaList = '  Refreshes the model list from the configured Ollama server.';
  rsAgentConfig_BehOllamaListDetail = '  Displays installed models after the refresh completes.';
  rsAgentConfig_BehOllamaPs = '  Displays models currently loaded in memory.';
  rsAgentConfig_BehOllamaShow = '  Retrieves model information from the Ollama API and displays the response as JSON.';
  rsAgentConfig_BehOllamaPull = '  Downloads a model from the configured Ollama registry.';
  rsAgentConfig_BehOllamaPullProgress = '  Progress is displayed while the server reports download activity.';
  rsAgentConfig_BehOllamaPullCancel = '  Escape can request cancellation of the active download.';
  rsAgentConfig_BehOllamaRm = '  Deletes an installed model from the Ollama server.';
  rsAgentConfig_BehOllamaRmAlias = '  Alias: ollama delete <model>';
  rsAgentConfig_BehOllamaCopy = '  Copies an existing model under another name.';
  rsAgentConfig_BehOllamaCreate = '  Creates a model using a Modelfile on disk.';
  rsAgentConfig_BehOllamaLoad = '  Loads a model into memory using the Ollama API.';
  rsAgentConfig_BehOllamaUnload = '  Unloads a model from memory. The stop command is an alias.';
  rsAgentConfig_BehOllamaTest = '  Runs a benchmark generation request against the selected model.';
  rsAgentConfig_BehOllamaTestPrompt = 'Fixed benchmark prompt.';
  rsAgentConfig_BehOllamaTestGen = 'Up to 512 generated tokens.';
  rsAgentConfig_BehOllamaTestResults = 'Load time, prompt evaluation, generation time and token rates.';
  rsAgentConfig_BehOllamaVersion = '  Retrieves and displays the server version.';
  rsAgentConfig_BehOllamaVersionAlias = '  Aliases: ollama --version, ollama -v';
  rsAgentConfig_BehExit = '  Terminates the terminal session.';
  rsAgentConfig_BehExitEsc = '  On Windows, press Esc twice with an empty prompt.';
  rsAgentConfig_BehExitEscDelay = '  Both presses must occur within term.escdelay.';
  rsAgentConfig_BehExitEscClear = '  If the prompt contains text, the first Esc clears it.';
  rsAgentConfig_BehExitEscAsk = '  During ask_user, double-Esc cancels the current question instead.';
  rsAgentConfig_BehCd = '  Changes the terminal working directory.';
  rsAgentConfig_BehCdCmd = '  cd /d <path>  (CMD-compatible drive switching)';
  rsAgentConfig_BehCdDrive = '  cd <drive>:   (Windows)';
  rsAgentConfig_BehCdNoArg = '  Without a path, displays the current working directory.';
  rsAgentConfig_BehCdRelative = '  Relative paths are resolved against the current terminal directory.';
  rsAgentConfig_BehCdAbsolute = '  Absolute paths are used directly.';
  rsAgentConfig_BehCdExist = '  The target directory must exist.';
  rsAgentConfig_BehPwd = '  Displays the current terminal working directory.';
  rsAgentConfig_BehCls = '  Clears the terminal screen and the current chat history.';
  rsAgentConfig_BehClsHist = '  Clears agent conversation history and usage counters.';
  rsAgentConfig_BehClsBuffers = '  Clears terminal chat buffers and shell output buffers.';
  rsAgentConfig_BehClsNoNew = '  Does not create a new chat.';
  rsAgentConfig_BehClsShortcut = '  Windows shortcut: Alt+Delete.';
  rsAgentConfig_BehNew = '  Creates a new chat and switches to it.';
  rsAgentConfig_BehNewInherit = '  A new chat inherits the mode selected by the agent implementation.';
  rsAgentConfig_BehNewProject = '  The project form creates a project through the host project event.';
  rsAgentConfig_BehNewShortcut = '  Windows shortcut: Ctrl+N creates a new chat.';
  rsAgentConfig_BehRemove = '  Removes a chat or project.';
  rsAgentConfig_BehRemoveQuotes = '  Chat names may be enclosed in double quotes.';
  rsAgentConfig_BehRemoveRestore = '  Removing a chat restores the active chat.';
  rsAgentConfig_BehRemoveProject = '  Project removal is delegated to the host project handler.';
  rsAgentConfig_BehRemoveShortcut = '  Windows shortcut: Ctrl+Shift+Delete deletes the active chat after confirmation.';
  rsAgentConfig_BehHistory = '  Displays commands stored in the terminal input history.';
  rsAgentConfig_BehHistoryNotChat = '  This is terminal command history, not the agent conversation history.';
  rsAgentConfig_BehHistoryNav = '  Windows shortcuts: Ctrl+Up/Down navigate history; Ctrl+Delete removes the selected entry.';
  rsAgentConfig_BehHistoryJump = '  Ctrl+Shift+Up/Down jump to the first or last history entry.';
  rsAgentConfig_BehHelp = '  Displays the main help, a help section or detailed command documentation.';
  rsAgentConfig_BehHelpSection = '  Section names are handled by FormatHelpSection.';
  rsAgentConfig_BehHelpDetailed = '  Detailed command names are handled by FormatDetailedHelp.';
  rsAgentConfig_BehHelpCase = '  Command names are case-insensitive.';
  rsAgentConfig_BehHelpAliases = '  Aliases: h and ?.';
  rsAgentConfig_BehSet = '  Changes an agent, terminal or session property.';
  rsAgentConfig_BehSetTerm = '  term.* properties are handled by SetTermProperty.';
  rsAgentConfig_BehSetAgent = '  Other supported properties are handled by SetAgentProperty.';
  rsAgentConfig_BehSetDedicated = '  mode, plan, chat, chatname, chatprompt and project settings have dedicated handlers.';
  rsAgentConfig_BehSetParse = '  Values are parsed according to the property type.';
  rsAgentConfig_BehSetShortcut = '  Windows shortcut: Ctrl+Space cycles through the available agent modes.';
  rsAgentConfig_BehSetBool = 'on, off, true, false, yes, no, 1, 0.';
  rsAgentConfig_BehSetInt = 'Decimal integer, subject to property-specific limits.';
  rsAgentConfig_BehSetList = 'Comma-separated values; none clears a list where supported.';
  rsAgentConfig_BehSetText = 'Text value; some prompt properties support from <file>.';
  rsAgentConfig_BehGet = '  Reads the current value of a property or session setting.';
  rsAgentConfig_BehGetMode = 'Current agent mode.';
  rsAgentConfig_BehGetPlan = 'Current execution plan.';
  rsAgentConfig_BehGetChat = 'List of chats; an asterisk marks the active chat.';
  rsAgentConfig_BehGetChatName = 'Name of the active chat.';
  rsAgentConfig_BehGetChatPrompt = 'Additional instructions for the active chat.';
  rsAgentConfig_BehGetProject = 'Project list and current project.';
  rsAgentConfig_BehGetProjectPrompt = 'Additional project instructions.';
  rsAgentConfig_BehGetTerm = 'Terminal properties.';
  rsAgentConfig_BehGetOther = 'Agent and Ollama properties.';
  rsAgentConfig_BehConfig = '  Displays the current agent, Ollama and terminal configuration.';
  rsAgentConfig_BehConfigColors = '  The colors argument displays the terminal color configuration.';
  rsAgentConfig_BehConfigMarkdown = '  Configuration output is formatted as a Markdown document.';
  rsAgentConfig_BehSystemPrompt = '  Displays the generated system prompt currently assembled by the agent.';
  rsAgentConfig_BehSystemPromptTools = '  Includes the effective agent instructions and currently available tool schema.';
  rsAgentConfig_BehSystemPromptAvail = '  Tool availability depends on the active mode and model capabilities.';
  rsAgentConfig_BehSystemPromptNoMod = '  This command displays the generated prompt; it does not modify it.';
  rsAgentConfig_BehSkill = '  Manages installed Agent Skills and accesses configured web source.';
  rsAgentConfig_BehSkillStore = '  Skills are stored in the application settings directory under skills/.';
  rsAgentConfig_BehSkillSearch = '  Search returns skill IDs that can be passed to fetch.';
  rsAgentConfig_BehSkillFetch = '  Fetch does not overwrite an existing skill.';
  rsAgentConfig_BehSkillSet = '  Set replaces the complete SKILL.md file.';
  rsAgentConfig_BehSkillRemove = '  Remove deletes the selected skill directory.';
  rsAgentConfig_BehModels = '  Refreshes the installed model list from the configured Ollama server.';
  rsAgentConfig_BehModelsFresh = '  Always requests a fresh model list.';
  rsAgentConfig_BehModelsRequires = '  Requires an attached agent and OllamaManager.';
  rsAgentConfig_BehOllama = '  Manages models through the Ollama HTTP API.';
  rsAgentConfig_BehOllamaNoCli = '  The command does not invoke the external Ollama CLI.';
  rsAgentConfig_BehOllamaListCmd = 'List installed models.';
  rsAgentConfig_BehOllamaPsCmd = 'List running models.';
  rsAgentConfig_BehOllamaShowCmd = 'Show model information.';
  rsAgentConfig_BehOllamaPullCmd = 'Download a model.';
  rsAgentConfig_BehOllamaRmCmd = 'Delete a model.';
  rsAgentConfig_BehOllamaCopyCmd = 'Copy a model.';
  rsAgentConfig_BehOllamaCreateCmd = 'Create a model from a Modelfile.';
  rsAgentConfig_BehOllamaLoadCmd = 'Load or unload a model.';
  rsAgentConfig_BehOllamaTestCmd = 'Run a benchmark.';
  rsAgentConfig_BehOllamaContextCmd = 'Inspect or change context size.';
  rsAgentConfig_BehOllamaVersionCmd = 'Show server version.';
  rsAgentConfig_BehOllamaHelpCmd = 'Show Ollama command help.';
  rsAgentConfig_BehOllamaContextHint = '  Use help ollama.context for detailed context configuration help.';
  rsAgentConfig_BehVersion = '  Invokes the host version-check event when assigned.';
  rsAgentConfig_BehVersionNoEvent = '  If no event is assigned, displays the application name.';
  rsAgentConfig_BehOllamaContextArg = 'Non-negative integer specifying the context window size in tokens.';

  // FormatOllamaHelp
  rsAgentConfig_OllamaHelpIntro = 'Ollama server management via the API, no external CLI';
  rsAgentConfig_OllamaHelpList = 'List';
  rsAgentConfig_OllamaHelpModels = 'Models';
  rsAgentConfig_OllamaHelpMemory = 'Memory';
  rsAgentConfig_OllamaHelpOther = 'Other';
  rsAgentConfig_OllamaHelpCtxExamples = 'Context examples';
  rsAgentConfig_OllamaHelpInstalled = 'installed models';
  rsAgentConfig_OllamaHelpRunning = 'running models';
  rsAgentConfig_OllamaHelpDetails = 'details as JSON';
  rsAgentConfig_OllamaHelpVersion = 'server version';
  rsAgentConfig_OllamaHelpPull = 'download from registry';
  rsAgentConfig_OllamaHelpRm = 'delete installed model';
  rsAgentConfig_OllamaHelpCopy = 'copy under a new name';
  rsAgentConfig_OllamaHelpCreate = 'build from a Modelfile';
  rsAgentConfig_OllamaHelpLoad = 'load into memory';
  rsAgentConfig_OllamaHelpUnload = 'unload from memory';
  rsAgentConfig_OllamaHelpStop = 'same as unload';
  rsAgentConfig_OllamaHelpTest = 'run a model performance benchmark';
  rsAgentConfig_OllamaHelpCtx = 'show current context window';
  rsAgentConfig_OllamaHelpCtxSet = 'set context window, 0 = default';
  rsAgentConfig_OllamaHelpHelp = 'this help';
  rsAgentConfig_OllamaHelpCtx8k = 'set 8K tokens';
  rsAgentConfig_OllamaHelpCtx32k = 'set 32K tokens';
  rsAgentConfig_OllamaHelpCtx256k = 'set 256K tokens';
  rsAgentConfig_OllamaHelpCtxDefault = 'use Ollama default';
  rsAgentConfig_OllamaHelpCtxNote = 'Values are specified in tokens, not thousands';
  rsAgentConfig_OllamaHelpNoShell = '  Uses baseurl, never invokes the shell';

  // Placeholder descriptions: term.agentstatsformat
  rsAgentConfig_PhDuration = 'Total elapsed time of the agent run.';
  rsAgentConfig_PhOps = 'Total number of operations: tools, thinking blocks and answer blocks.';
  rsAgentConfig_PhToolCount = 'Number of tool calls.';
  rsAgentConfig_PhToolDuration = 'Total time spent executing tools.';
  rsAgentConfig_PhThinkingCount = 'Number of thinking blocks.';
  rsAgentConfig_PhThinkingDuration = 'Total time spent generating thinking content.';
  rsAgentConfig_PhAnswerCount = 'Number of answer blocks.';
  rsAgentConfig_PhAnswerDuration = 'Total time spent generating answer content.';
  rsAgentConfig_PhPromptTokens = 'Number of new prompt tokens added to the context during the current agent run.';
  rsAgentConfig_PhEvalTokens = 'Total number of tokens generated by the model during the current agent run.';
  rsAgentConfig_PhTotalTokens = 'Sum of new prompt and generated tokens during the current agent run.';
  rsAgentConfig_PhCachedTokens =
    'Total number of cached prompt tokens reported across successful model requests during the current agent run.';
  rsAgentConfig_PhContextUsed = 'Current context size reported after the last model request.';
  rsAgentConfig_PhContextTotal = 'Configured total capacity of the model context window.';
  rsAgentConfig_PhPromptDuration = 'Time spent evaluating the prompt.';
  rsAgentConfig_PhEvalDuration = 'Time spent generating tokens.';
  rsAgentConfig_PhModelDuration = 'Total model execution time.';
  rsAgentConfig_PhLoadDuration = 'Time spent loading the model.';
  rsAgentConfig_PhPromptSpeed = 'Prompt evaluation speed in tokens per second.';
  rsAgentConfig_PhEvalSpeed = 'Generation speed in tokens per second.';
  rsAgentConfig_BehStatsDuration = '  Duration values use the terminal elapsed-time formatter.';
  rsAgentConfig_BehStatsSpeed = '  Speed values are formatted with one decimal place.';
  rsAgentConfig_BehStatsTokens = '  Token counts are rounded to the nearest whole K (1000 tokens), for example 256K.';
  rsAgentConfig_BehStatsUnavailable = '  If a statistic is unavailable, its numeric value can be zero.';
  rsAgentConfig_BehStatsUnknown = '  Unknown placeholders are not expanded and remain in the output.';

  // Placeholder descriptions: term.toolcall
  rsAgentConfig_PhOp = 'Operation category or marker.';
  rsAgentConfig_PhName = 'Tool name formatted for display.';
  rsAgentConfig_PhTarget = 'Primary target extracted from tool arguments.';
  rsAgentConfig_PhPreview = 'Formatted tool preview, displayed when ShowToolRead or ShowToolWrite allows it.';
  rsAgentConfig_PhArgs = 'Detailed JSON arguments, displayed when ShowToolOutput is enabled.';
  rsAgentConfig_PhResult = 'Marks the position where the tool result is displayed.';
  rsAgentConfig_BehToolCallJsonRef = '  JSON argument fields can also be referenced by their field names.';
  rsAgentConfig_BehToolCallJsonAvail = '  The actual available fields depend on the tool being executed.';
  rsAgentConfig_BehToolCallJsonSchema = '  Use the argument field names supplied by the tool schema.';
  rsAgentConfig_BehToolCallArgsBlock = '  A line containing only {args} is handled as a dedicated argument block.';
  rsAgentConfig_BehToolCallArgsHidden = '  The arguments block is hidden when term.showtooloutput is disabled.';
  rsAgentConfig_BehToolCallResultPoint = '  A line containing {result} is a result insertion point, not ordinary text.';
  rsAgentConfig_BehToolCallResultAfter = '  The result is displayed after the tool execution completes.';
  rsAgentConfig_BehToolCallFinishOwn = '  The finish tool has its own display and does not use the normal template.';

  // Placeholder descriptions: term.prompt
  rsAgentConfig_PhInfo = 'Combined model label and context usage when available.';
  rsAgentConfig_PhModel = 'Current model name.';
  rsAgentConfig_PhDefault = 'Default model label when no model is selected.';
  rsAgentConfig_PhPath = 'Current working directory.';
  rsAgentConfig_PhShell = 'Symbol identifying the active shell.';
  rsAgentConfig_PhMode = 'Current agent mode.';
  rsAgentConfig_PhPlan = 'Compact current plan status or position.';
  rsAgentConfig_PhProject = 'Current project name.';
  rsAgentConfig_PhChat = 'Current chat name.';
  rsAgentConfig_PhChatIndex = 'Current chat position.';
  rsAgentConfig_PhContextPercent = 'Context usage percentage.';
  rsAgentConfig_PhContext = 'Combined used/total context value.';
  rsAgentConfig_PhContextUsedKb = 'Used context in thousands of tokens.';
  rsAgentConfig_PhContextTotalKb = 'Total context in thousands of tokens.';
  rsAgentConfig_PhContextKb = 'Combined context value in thousands of tokens.';

  // term.color detailed help notes
  rsAgentConfig_BehTermColorRolesHint = '  Use help colors for the complete list of supported color roles.';

  { OllamaUtils }
  rsOllamaUtils_CannotCreateBatchFile = 'Cannot create temporary batch file';
  rsOllamaUtils_CannotCreatePsScript = 'Cannot create temporary PowerShell script';
  rsOllamaUtils_TruncatedMarker = '...[truncated, original %d bytes]';

implementation

initialization

  {$I ollamakit.lrs}

end.
