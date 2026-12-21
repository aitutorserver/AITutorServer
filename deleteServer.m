%% If you want to restart server without closing the MATLAB session.
delete(instrfindall)            % For legacy objects
delete(timerfindall)            % To be extra safe
if exist('mainServer','var') && isvalid(mainServer)
    delete(mainServer);
end
if exist('clientServers','var')
    for k = 1:numel(clientServers.keys)
        srv = clientServers(clientServers.keys{k});
        if isvalid(srv)
            delete(srv);
        end
    end
end
clear;clc