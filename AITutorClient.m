classdef AITutor < matlab.apps.AppBase

    % Properties that correspond to app components
    properties (Access = public)
        UIFigure  matlab.ui.Figure
        HTML      matlab.ui.control.HTML
    end


    properties (Access = private)
        % Address of the computer running multiClientServer
        ServerIP char = 'enter-server-ip-here'
        MainPort double = 10

        UserID char = ''
        PromptLength char = 'Short'
        Theme char = 'Dark'

        ConversationHistory cell = cell(0,2)
        IsBusy logical = false
    end

    methods (Access = private)

        function sendToHTML(app, msg)

            if isempty(app.HTML) || ~isvalid(app.HTML)
                return;
            end

            app.HTML.Data = msg;
            drawnow;

        end

        % Read one line of JSON from the server
        function [data, rawText] = readJSONResponse(~, client, timeoutSeconds)

            configureTerminator(client, "LF");

            rawText = "";
            startTime = tic;

            while toc(startTime) < timeoutSeconds

                if client.NumBytesAvailable > 0

                    line = readline(client);
                    line = string(line);

                    % Ignore empty lines
                    if ismissing(line) || strlength(strtrim(line)) == 0
                        pause(0.05);
                        continue;
                    end

                    rawText = strtrim(line);

                    try
                        data = jsondecode(char(rawText));
                        return;
                    catch ME
                        error('AITutor:InvalidJSON', ...
                            'Received text was not valid JSON: %s\n%s', ...
                            char(rawText), ME.message);
                    end
                end

                pause(0.05);
                drawnow limitrate;
            end

            error('AITutor:Timeout', ...
                'No complete JSON response was received. Raw response: [%s]', ...
                char(rawText));
        end

        function sendPrompt(app, userPrompt)

            if app.IsBusy
                return;
            end

            app.IsBusy = true;
            cleanupRequest = onCleanup(@() finishRequest(app));

            userPrompt = string(userPrompt);

            userMsg = struct();
            userMsg.type = 'message';
            userMsg.sender = 'user';
            userMsg.text = char(userPrompt);
            sendToHTML(app, userMsg);

            thinkingMsg = struct();
            thinkingMsg.type = 'thinking';
            thinkingMsg.text = 'Connecting to server...';
            sendToHTML(app, thinkingMsg);

            statusMsg = struct();
            statusMsg.type = 'status';
            statusMsg.state = 'busy';
            statusMsg.text = 'Connecting...';
            sendToHTML(app, statusMsg);

            try
                % Step 1: Request an available worker port.
                maxRetries = 3;
                workerPort = [];
                handshakeID = sprintf('%s_%04d', app.UserID, randi(9999));

                for attempt = 1:maxRetries

                    try
                        mainClient = tcpclient( ...
                            app.ServerIP, ...
                            app.MainPort, ...
                            'Timeout', 30);

                        handshakePayload = struct();
                        handshakePayload.id = handshakeID;
                        handshakePayload.prompt = 'init';

                        encodedHandshake = jsonencode(handshakePayload);

                        write( ...
                            mainClient, ...
                            uint8([encodedHandshake newline]));

                        [handshakeData, ~] = readJSONResponse( ...
                            app, ...
                            mainClient, ...
                            10);

                        clear mainClient

                        if ~isfield(handshakeData, 'redirectPort')
                            error( ...
                                'AITutor:MissingWorkerPort', ...
                                'The server did not return redirectPort.');
                        end

                        workerPort = double(handshakeData.redirectPort);
                        break;

                    catch handshakeError

                        if exist('mainClient', 'var')
                            clear mainClient
                        end

                        if attempt == maxRetries
                            rethrow(handshakeError);
                        end

                        thinkingMsg.text = sprintf( ...
                            'Server busy. Retrying attempt %d of %d...', ...
                            attempt + 1, ...
                            maxRetries);

                        sendToHTML(app, thinkingMsg);
                        pause(2);
                    end
                end

                if isempty(workerPort)
                    error( ...
                        'AITutor:NoWorker', ...
                        'The server did not assign an AI worker.');
                end

                thinkingMsg.text = ...
                    'Connected. Preparing your answer...';
                sendToHTML(app, thinkingMsg);

                % Step 2: Send the username, prompt and reply length to the worker.
                workerClient = tcpclient( ...
                    app.ServerIP, ...
                    workerPort, ...
                    'Timeout', 30);

                requestPayload = struct();
                requestPayload.username = app.UserID;
                requestPayload.prompt = char(userPrompt);
                requestPayload.detailLevel = lower(app.PromptLength);

                encodedRequest = jsonencode(requestPayload);

                write( ...
                    workerClient, ...
                    uint8([encodedRequest newline]));

                thinkingMsg.text = 'AI Tutor is thinking...';
                sendToHTML(app, thinkingMsg);

                [responseData, rawResponse] = readJSONResponse( ...
                    app, ...
                    workerClient, ...
                    30);

                clear workerClient

                if isfield(responseData, 'response')
                    aiText = string(responseData.response);

                elseif isfield(responseData, 'error')
                    aiText = "Server error: " + string(responseData.error);

                else
                    aiText = ...
                        "The server returned JSON without a response field." + ...
                        newline + ...
                        "Raw response:" + ...
                        newline + ...
                        string(rawResponse);
                end

                aiMsg = struct();
                aiMsg.type = 'message';
                aiMsg.sender = 'ai';
                aiMsg.text = char(aiText);
                sendToHTML(app, aiMsg);

                app.ConversationHistory(end+1, :) = { ...
                    char(userPrompt), ...
                    char(aiText)};

                statusMsg.type = 'status';
                statusMsg.state = 'success';
                statusMsg.text = 'Ready';
                sendToHTML(app, statusMsg);

            catch ME

                if exist('mainClient', 'var')
                    clear mainClient
                end

                if exist('workerClient', 'var')
                    clear workerClient
                end

                errorMsg = struct();
                errorMsg.type = 'message';
                errorMsg.sender = 'ai';
                errorMsg.variant = 'error';
                errorMsg.text = ['Error: ' ME.message];
                sendToHTML(app, errorMsg);

                statusMsg.type = 'status';
                statusMsg.state = 'error';
                statusMsg.text = 'Connection error';
                sendToHTML(app, statusMsg);

            end

        end

        function finishRequest(app)

            app.IsBusy = false;

            if isempty(app.HTML) || ~isvalid(app.HTML)
                return;
            end

            uiMsg = struct();
            uiMsg.type = 'uiState';
            uiMsg.busy = false;

            sendToHTML(app, uiMsg);

        end

        function resetConversation(app)

            sendResetToServer(app);

            app.ConversationHistory = cell(0,2);

            clearMsg = struct();
            clearMsg.type = 'clear';
            sendToHTML(app, clearMsg);

            statusMsg = struct();
            statusMsg.type = 'status';
            statusMsg.state = 'ready';
            statusMsg.text = 'Ready';
            sendToHTML(app, statusMsg);

        end

        % Ask the server to forget this user's conversation
        function sendResetToServer(app)

            if isempty(strtrim(app.UserID))
                return;
            end

            try
                mainClient = tcpclient(app.ServerIP, app.MainPort, 'Timeout', 10);
                write(mainClient, uint8([jsonencode(struct('prompt', 'init')) newline]));
                handshakeData = readJSONResponse(app, mainClient, 10);
                clear mainClient

                if ~isfield(handshakeData, 'redirectPort')
                    return;
                end

                workerClient = tcpclient(app.ServerIP, ...
                    double(handshakeData.redirectPort), 'Timeout', 10);
                resetRequest = struct('username', app.UserID, 'reset', true);
                write(workerClient, uint8([jsonencode(resetRequest) newline]));
                readJSONResponse(app, workerClient, 10);
                clear workerClient
            catch
                % The screen is still cleared if the server cannot be reached
            end

        end

        function downloadConversation(app)

            if isempty(app.ConversationHistory)
                uialert( ...
                    app.UIFigure, ...
                    'No conversation history is available.', ...
                    'Empty Session');
                return;
            end

            lines = strings(0,1);

            lines(end+1,1) = "MATLAB AI Tutor Conversation";
            lines(end+1,1) = ...
                "Saved: " + string(datetime('now'));
            lines(end+1,1) = string(repmat('=', 1, 50));
            lines(end+1,1) = "";

            for index = 1:size(app.ConversationHistory, 1)

                lines(end+1,1) = "Prompt " + index + ":";
                lines(end+1,1) = string( ...
                    app.ConversationHistory{index,1});
                lines(end+1,1) = "";

                lines(end+1,1) = "Response " + index + ":";
                lines(end+1,1) = string( ...
                    app.ConversationHistory{index,2});
                lines(end+1,1) = "";

                lines(end+1,1) = string(repmat('-', 1, 50));
                lines(end+1,1) = "";

            end

            timestamp = char(datetime( ...
                'now', ...
                'Format', ...
                'yyyyMMdd_HHmmss'));

            downloadMsg = struct();
            downloadMsg.type = 'download';
            downloadMsg.filename = ...
                ['AI_Tutor_History_' timestamp '.txt'];
            downloadMsg.text = char(strjoin(lines, newline));

            sendToHTML(app, downloadMsg);

        end
    end


    % Callbacks that handle component events
    methods (Access = private)

        % Code that executes after component creation
        function startupFcn(app)
                % Fill the browser window
                app.UIFigure.Position = [0 0 1920 1080];
                app.HTML.Position = [0 0 1920 1080];

                app.UIFigure.Name = 'MATLAB AI Tutor';
                app.UIFigure.Color = [0.07 0.07 0.08];

                % Find the supporting HTML interface.
                htmlFile = which('matlab_ai_tutor.html');

                if isempty(htmlFile)
                    appFolder = fileparts(mfilename('fullpath'));
                    htmlFile = fullfile(appFolder, 'matlab_ai_tutor.html');
                end

                if ~isfile(htmlFile)
                    uialert(app.UIFigure, ...
                        ['Cannot find matlab_ai_tutor.html. Place it in the same ' ...
                        'folder as AITutor.mlapp.'], ...
                        'Missing Interface File');
                    return;
                end

                app.HTML.HTMLSource = htmlFile;

                drawnow;
                pause(0.2);

                initMsg = struct();
                initMsg.type = 'initControls';
                initMsg.userId = app.UserID;
                initMsg.promptLength = app.PromptLength;
                initMsg.theme = app.Theme;
                app.HTML.Data = initMsg;

                drawnow;

                statusMsg = struct();
                statusMsg.type = 'status';
                statusMsg.state = 'ready';
                statusMsg.text = 'Ready';
                app.HTML.Data = statusMsg;

                drawnow;
        end

        % Data changed function: HTML
        function HTMLDataChanged(app, event)

            msg = app.HTML.Data;

            if ~isstruct(msg) || ~isfield(msg, 'type')
                return;
            end

            switch string(msg.type)

                case "submitPrompt"

                    if ~isfield(msg, 'text')
                        return;
                    end

                    prompt = strtrim(string(msg.text));

                    if strlength(prompt) == 0
                        return;
                    end

                    if isempty(strtrim(app.UserID))
                        uiMsg = struct();
                        uiMsg.type = 'uiState';
                        uiMsg.busy = false;
                        app.HTML.Data = uiMsg;
                        drawnow;

                        statusMsg = struct();
                        statusMsg.type = 'status';
                        statusMsg.state = 'error';
                        statusMsg.text = 'User ID required';
                        app.HTML.Data = statusMsg;
                        drawnow;

                        uialert(app.UIFigure, ...
                            'Enter a User ID in the controls menu.', ...
                            'User ID Required');
                        return;
                    end

                    sendPrompt(app, prompt);

                case "userIdChanged"

                    if isfield(msg, 'value')
                        app.UserID = char(strtrim(string(msg.value)));
                    end

                case "promptLengthChanged"

                    if isfield(msg, 'value')
                        value = string(msg.value);

                        if any(value == ["Short", "Medium", "Long"])
                            app.PromptLength = char(value);
                        end
                    end

                case "themeChanged"

                    if isfield(msg, 'value')
                        value = string(msg.value);

                        if value == "Light"
                            app.Theme = 'Light';
                            app.UIFigure.Color = [0.98 0.98 0.98];
                        else
                            app.Theme = 'Dark';
                            app.UIFigure.Color = [0.07 0.07 0.08];
                        end
                    end

                case "resetChat"

                    resetConversation(app);

                case "downloadChat"

                    downloadConversation(app);

            end
        end
    end

    % Component initialization
    methods (Access = private)

        % Create UIFigure and components
        function createComponents(app)

            % Create UIFigure and hide until all components are created
            app.UIFigure = uifigure('Visible', 'off');
            app.UIFigure.Position = [100 100 640 480];
            app.UIFigure.Name = 'MATLAB App';

            % Create HTML
            app.HTML = uihtml(app.UIFigure);
            app.HTML.DataChangedFcn = createCallbackFcn(app, @HTMLDataChanged, true);
            app.HTML.Position = [1 1 640 480];

            % Show the figure after all components are created
            app.UIFigure.Visible = 'on';
        end
    end

    % App creation and deletion
    methods (Access = public)

        % Construct app
        function app = AITutor

            % Create UIFigure and components
            createComponents(app)

            % Register the app with App Designer
            registerApp(app, app.UIFigure)

            % Execute the startup function
            runStartupFcn(app, @startupFcn)

            if nargout == 0
                clear app
            end
        end

        % Code that executes before app deletion
        function delete(app)

            % Delete UIFigure when app is deleted
            delete(app.UIFigure)
        end
    end
end
