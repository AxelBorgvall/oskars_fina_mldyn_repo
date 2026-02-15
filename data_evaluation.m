close all
dataStruct = logData;
end_sample = 31000;

fields = fieldnames(dataStruct);
% for k = 2:numel(fields)
%     disp(k)
%     figure('Name', fields{k}, 'Color', 'w');
%     % Access the content of this field dynamically
%     element = dataStruct.(fields{k});
%     t = element(:,1);
%     y = element(:,2);
%     plot(t, y, 'LineWidth', 1.5, 'DisplayName', fields{k});
% end
figure

t = logData.GPS_speed(:,1);
y = logData.GPS_speed(:,2);
plot(t, y, 'LineWidth', 1.5, 'DisplayName', "GPS Speed");

% Formatting
grid on;
xlabel('Time');
ylabel('Data Amplitude');
title('Plot of All Fields in Structure');

% 'Interpreter', 'none' ensures underscores in names don't mess up the text
legend('show', 'Location', 'best', 'Interpreter', 'none'); 

hold off;


y = [logData.ls_trimAng(1:31000,2), logData.ls_listAng(1:31000,2),logData.ls_yawRate(1:31000,2)];
u = [logData.h_PortIn(1:31000,2), logData.h_StbdIn(1:31000,2), logData.a_PortRollFinIn(1:31000,2), logData.a_StbdRollFinIn(1:31000,2), logData.re_rudderPos(1:31000,2)];
data = iddata(y, u);

data.OutputName = {'Pitch angle', 'Roll angle', 'Yaw rate'};
data.OutputUnit = {'deg', 'deg', 'deg/s'};
data.InputName = {'Port Tab', 'Stbd Tab', 'Port Fin', 'Stbd Fin', 'Rudder'};
data.InputUnit = {'deg', 'deg', '%', '%', 'deg'};
figure
plot(logData.h_PortIn(1:end_sample,2)-logData.h_StbdIn(1:end_sample,2))
title('Diffrence port-stbd');
figure
%y = [logData.ls_trimAng(1:end_sample,2)];
%u = [min(logData.h_PortIn(1:end_sample,2), logData.h_StbdIn(1:end_sample,2))];
%data = iddata(y, u, 0.05);

% data.OutputName = {'Pitch angle'};
% data.OutputUnit = {'deg'};
% data.InputName = {'Tab'};
% data.InputUnit = {'%'};

disp(data) 
plot(data)
legend('show')

data_pitch = data(:, 1, :); 
%data_roll  = data(:, 2, :); 

nu = 4;

nkmin = 0 * ones(1, nu);
nkmax = 5 * ones(1, nu);

% disp('Estimating Pitch Delays...');
% nk_pitch = delayest(data_pitch, 2, 2, nkmin, nkmax);
% disp(nk_pitch);

%disp('Estimating Roll Delays...');
%nk_roll = delayest(data_roll, 2, 2, nkmin, nkmax); 
%disp(nk_roll);

% data_d = detrend(data);
% 
% data_est = data(1:3000); 
% data_val = data(3001:end);
% 
% ny = 2; %outputs
% nu = 4; %inputs
% 
% na = 4 * ones(ny, ny); 
% nb = 4 * ones(ny, nu); 
% nk = [nk_pitch;   
%       nk_roll];
% orders = [na, nb, nk]; 
% figure;
% 
% sys_linear = ssest(data_est, 4);
% compare(data_val, sys_linear);
% figure;
% % sys_nl = nlarx(data_est, orders);
% % compare(data_val, sys_nl);
