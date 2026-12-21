function userMap = loadUsers(userFile)
%  Load registered users from users.xlsx.
%   Reads the user spreadsheet and returns a containers.Map where
%   both the key and value are the username.
% Currently the file used contains two columns username and password. 
% The password column is redundant for now and not used but can be
% implemented in future to authenticate.

    if nargin < 1
        userFile = "C:\AI Tutor\users.xlsx";
    end

     if ~isfile(userFile)
        error("User file not found: %s",userFile);
    end

     T = readtable(userFile, ...
        'ReadVariableNames',true, ...
        'TextType',"string");

      if ~ismember("username",string(T.Properties.VariableNames))
        error("users.xlsx must contain a column named 'username'.");
    end

    usernames = strtrim(T.username);

    usernames = usernames(usernames ~= "");
    usernames = unique(usernames,'stable');
    keys = cellstr(usernames);

    userMap = containers.Map(keys,keys);

end