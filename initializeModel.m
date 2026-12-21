function model = initializeModel()
%   INITIALIZEMODEL  Initialize the MATLAB LLM model.
%   Loads the OpenAI API key from openai.env and creates a GPT model.
%   Returns: model   MATLAB LLM object

    modelName = "gpt-4o";  
    % Load API key
    loadenv("openai.env");
    apiKey = getenv("apiKey");
    if isempty(apiKey)
        error("OpenAI API key not found in openai.env");
    end

    % Create model

    model = openAIChat( ...
        'ApiKey', apiKey, ...
        'Model', modelName, ...
        'Temperature', 0.5,...
        'TimeOut', 60);
end