clear all
close all
%% 1. Load Data
if ~exist('logData', 'var')
    if exist('../SystemIdentifieringsdata Targa 31/SiMätning-0000.mat', 'file')
        load('../SystemIdentifieringsdata Targa 31/SiMätning-0000.mat');
    else
        error('Data file not found. Check path.');
    end
end

%% 2. Master Time & Adaptive Sampling
t_raw = logData.ls_trimAng(:, 1);
Ts = mean(diff(t_raw)); 
fprintf('Detected Sampling Time: %.4f seconds\n', Ts);
t_uniform = t_raw(1) : Ts : t_raw(end);

%% 3. Interpolate All Signals
% States
y_pitch = interp1(logData.ls_trimAng(:,1), logData.ls_trimAng(:,2), t_uniform, 'linear')';
speed   = interp1(logData.se_speed(:,1), logData.se_speed(:,2), t_uniform, 'linear')';
% Inputs
u_port  = interp1(logData.h_PortIn(:,1), logData.h_PortIn(:,2), t_uniform, 'previous')';
u_stbd  = interp1(logData.h_StbdIn(:,1), logData.h_StbdIn(:,2), t_uniform, 'previous')';
u_mean  = (u_port + u_stbd) / 2;
% Fins (for context)
if isfield(logData, 'a_PortRollFinIn')
    f1 = interp1(logData.a_PortRollFinIn(:,1), logData.a_PortRollFinIn(:,2), t_uniform, 'previous')';
    f2 = interp1(logData.a_StbdRollFinIn(:,1), logData.a_StbdRollFinIn(:,2), t_uniform, 'previous')';
else
    f1 = interp1(logData.a_PortIn(:,1), logData.a_PortIn(:,2), t_uniform, 'previous')';
    f2 = interp1(logData.a_StbdIn(:,1), logData.a_StbdIn(:,2), t_uniform, 'previous')';
end
u_fins = (f1 + f2)' / 2;

% Fill NaNs
y_pitch = fillmissing(y_pitch, 'nearest');
u_mean  = fillmissing(u_mean, 'nearest');
u_fins  = fillmissing(u_fins, 'nearest');

%% 4. Find active sysid
id_flag = interp1(logData.si_ActiveIdent(:,1), logData.si_ActiveIdent(:,2), t_uniform, 'nearest');
idx_active = id_flag == 1; % Ensure boolean mask is created from the interpolated flag

if sum(idx_active) < 100
    warning('No active System ID experiment found! Using ENTIRE dataset.');
    % CHANGE: Set mask to true for the full length of the time vector
    %idx_active = true(size(t_uniform)); 
    idx_active(1/Ts:1500/Ts) = 1;

else
    fprintf('Found %d active samples (%.2f seconds).\n', sum(idx_active), sum(idx_active)*Ts);
end

% 2. Slice the Data (Raw Physics)
% The slicing below now uses the full dataset if the condition above was met
t_id = t_uniform(idx_active);
y_id = y_pitch(idx_active);   y_id = y_id(:);
u_id = u_mean(idx_active);    u_id = u_id(:);
f_id = u_fins(idx_active);    f_id = f_id(:);
u_diff_id = u_port(idx_active) - u_stbd(idx_active);

% --- 1. Filter Setup (Simple Low-Pass) ---
% Define the Cutoff Frequency (Hz)
% Adjust this value: Frequencies ABOVE this are removed.
% - For a Targa 31, boat motion is usually < 0.5 Hz.
% - Waves and noise are usually > 0.5 Hz.
f_cutoff_Hz = 2.5; 

% Calculate Sampling Frequency from your time vector
dt = mean(diff(t_id)); 
Fs = 1/dt;

% Normalize Cutoff for MATLAB (Nyquist Frequency)
Wn = f_cutoff_Hz / (Fs/2);

% Design 2nd Order Butterworth Low-Pass Filter
% [b, a] are the coefficients for the digital filter
[b, a] = butter(2, Wn, 'low'); 

% --- 2. Apply Filter (Zero-Phase) ---
% We use 'filtfilt' to filter forward and backward.
% This removes noise WITHOUT adding a time delay (Crucial for System ID).

y_filtered_clean = filtfilt(b, a, y_id); % Filter Output (Pitch)
u_filtered_clean = filtfilt(b, a, u_id); % Filter Input (Interceptors)

% --- 3. Visualization Check ---
figure('Name', 'Filter Performance Check');
subplot(2,1,1);
plot(t_id, y_id, 'k', 'LineWidth', 0.5); hold on;
plot(t_id, y_filtered_clean, 'r', 'LineWidth', 1.5);
ylabel('Pitch (deg)'); legend('Raw Data', 'Filtered Data');
title(['Low-Pass Filter (Cutoff = ' num2str(f_cutoff_Hz) ' Hz)']);
grid on; xlim([t_id(1) t_id(end)]);

subplot(2,1,2);
plot(t_id, u_id, 'k', 'LineWidth', 0.5); hold on;
plot(t_id, u_filtered_clean, 'b', 'LineWidth', 1.5);
ylabel('Interceptor Input'); legend('Raw Input', 'Filtered Input');
grid on; xlim([t_id(1) t_id(end)]);


% 3. Detrend
y_det = detrend(y_filtered_clean, 'constant');
u_det = detrend(u_filtered_clean, 'constant');
f_det = detrend(f_id, 'constant');

speed_id = logData.GPS_speed(:,2);
speed_id = speed_id(idx_active);


cog_id = logData.GPS_cog(:,2);
cog_id = cog_id(idx_active);

% 4. Create IDDATA
data_pitch = iddata(y_det, u_det, Ts);


%% 5. 
figure('Name', 'System ID Data Dashboard', 'Color', 'w');

%Speed (We need constant speed)
subplot(5,1,1);
plot(t_id, speed_id, 'r', 'LineWidth', 1.5); hold on;
ylabel('GPS speed');
title('Speed');
grid on;
xlim([t_id(1) t_id(end)]);

%SGPS cog
subplot(5,1,2);
plot(t_id, cog_id, 'r', 'LineWidth', 1.5); hold on;
ylabel('GPS cog');
title('Heading');
grid on;
xlim([t_id(1) t_id(end)]);

% Plot 1: The Inputs (What we controlled)
subplot(5,1,3);
plot(t_id, u_id, 'r', 'LineWidth', 1.5); hold on;
plot(t_id, f_id, 'Color', [0.7 0.7 0.7], 'LineWidth', 1); % Fins in grey
ylabel('Position (%)');
title('Inputs: Interceptors (Red) vs Fins (Grey)');
legend('Interceptors', 'Fins');
grid on;
xlim([t_id(1) t_id(end)]);

% Plot 2: The Output (Physical vs Filtered)
subplot(5,1,4);
    % 1. Plot the Raw "Noisy" Physical Motion (Black)
    plot(t_id, y_id, 'k', 'LineWidth', 1.0, 'DisplayName', 'Raw Pitch (Waves)');
    hold on;
    
    % 2. Plot the Filtered "Smooth" Motion (Red)
    % This represents the actual trim/course of the vessel without the bobbing
    plot(t_id, y_filtered_clean, 'r', 'LineWidth', 2.0, 'DisplayName', 'Filtered (Controller Input)');
    
    ylabel('Pitch (deg)');
    title('Output: Measured Pitch (Raw vs Filtered)');
    grid on;
    legend('show', 'Location', 'best'); % Add legend to identify lines
    xlim([t_id(1) t_id(end)]);
    hold off;

y_id=y_filtered_clean;

% Plot 3: The Model View (Detrended)
subplot(5,1,5);
plot(t_id, y_det, 'b'); hold on;
plot(t_id, u_det, 'r');
ylabel('Deviation');
title('Model View: Detrended Signals (Centered around 0)');
legend('Pitch (y)', 'Intercept (u)');
grid on;
xlim([t_id(1) t_id(end)]);

%TODO
fprintf("\nWe are identifying the pitch-dynamics of a vessel.  \nThe data we are working" + ...
    " with comes from a targa with 4 control surfaces. 2 interceptors and 2 roll stabilizing fins " + ...
    "located at the center of the vessel. \nWe will describe our project plot by plot.\n\nPress enter to continue")
pause()
fprintf("\n_____________________________________________________________________________________________________________________")
fprintf("\n\nWe have applied a low-pass filter to remove high freq sensor noise, the effect of this filter can be viewed in Figure 1.\n" + ...
    "\nIn Figure 2 we have plotted the data that we are intrested in for this system identification project.\n" + ...
    "We have choosen a part of the experiment were the speed and heading are mostly constant. The speed\n" + ...
    "needs to be constant because the hydrodynamics of the interceptors and hull changes with velocity which would\n" + ...
    "make it very difficult for us to derrive a good model. The heading does also need to be constant \n" + ...
    "because the waves is a colored disturbance and the effect of this disturbance changes based on the angle which the wave hits the hull.\n" + ...
    "\nPress Enter to continue")
pause()
fprintf("\n_____________________________________________________________________________________________________________________")
%% ---------------------------------------------------------
%% SECTION 6: HYPOTHESIS TESTING
%% ---------------------------------------------------------

% TEST 1: CLOSED LOOP CHECK
figure('Name', 'Hypothesis 1: Closed Loop Check'); clf;
[R_cl, lags] = xcorr(data_pitch.y, data_pitch.u, 200, 'normalized');
stem(lags, R_cl, 'filled', 'LineWidth', 1.5);
grid on; title('Hypothesis 1: Closed Loop Check (Interceptors -> Pitch)');
xlabel('Lag'); xline(0, 'r--');
[feedbackLevel, directFeedthrough] = checkFeedback(data_pitch);
display(feedbackLevel)


% colored noise check
figure('Name', 'colored noise'); clf;
[R, lags] = xcorr(data_pitch.y, 200, 'normalized');
stem(lags, R, 'filled', 'LineWidth', 1.5);
grid on; title('colored noise check, autocorr output (y)');
xlabel('Lag'); xline(0, 'r--');
fprintf("Our first hypothes we want to prove is wheter the system is closed loop or not\n" + ...
    "In Figure 3 the input-output correlation is plotted. We have the output correlated with inputs of diffrent lags.\n" + ...
    "We can see a high correlation at about 50 lag. 50 lags corresponds to 2.5s since we have a samplig time of 0.05s\n" + ...
    "We also have a correlation around lag -4.\n" + ...
    "\n This plot confuses us a bit. The negative lag indicates closed loop even though the dataset specifies that it should have been collected in open loop.")

fprintf("\nRegarding the physical delay: The peak at lag 50, indicates a 2.5 second delay.\n" + ...
    "This seems way too slow for a small boat to react.\n" + ...
    "It makes us suspicious that this might not be a real physical delay.\n\n" + ...
    "This is where Figure 4 (Colored Noise check) might clear things up. We are still very unsure though.\n" + ...
    "The autocorrelation of the output shows the exact same peak at lag 50.\n" + ...
    "This tells us the colored noise (waves) have a period of about 2.5s.\n" + ...
    "So, we think that the peak in Fig 3 is likely just colored noise, not the true input delay.\n" + ...
    "This would only be possible if the system was closed loop and the control input oscilated in the same freq as the output. ")
fprintf("\n\n Press Enter to continue")
pause()
fprintf("\n_____________________________________________________________________________________________________________________")

% TEST 2: SISO VALIDITY
idx_active = id_flag == 2; % Step response data
if sum(idx_active) < 100
    warning('No active System ID experiment found! Using ENTIRE dataset.');
    % CHANGE: Set mask to true for the full length of the time vector
    %idx_active = true(size(t_uniform)); 
    idx_active(1400/Ts:1500/Ts) = 1;

else
    fprintf('Found %d active samples (%.2f seconds).\n', sum(idx_active), sum(idx_active)*Ts);
end

% 2. Slice the Data (Raw Physics)
% The slicing below now uses the full dataset if the condition above was met
t = t_uniform(idx_active);
y = y_pitch(idx_active);   y_id = y_id(:);
u = u_mean(idx_active);    u_id = u_id(:);
f = u_fins(idx_active);    f_id = f_id(:);
u_diff = u_port(idx_active) - u_stbd(idx_active);
y = filtfilt(b, a, y); % Filter Output (Pitch)
u = filtfilt(b, a, u); % Filter Input (Interceptors)

data_step = iddata(detrend(y, 'constant'), detrend(u, 'constant'), Ts);

t_plot = t - t(1);

% %% 3. PLOT: THE GOLDEN TICKET (Step Response Analysis)
figure('Name', 'Hypothesis 4: Step Response Visual Check'); clf;

% --- Top Plot: The Control Inputs (Cause) ---
ax1 = subplot(2, 1, 1);
plot(t_plot, u, 'b', 'LineWidth', 1.5); hold on;
plot(t_plot, f, 'r', 'LineWidth', 1.5);
ylabel('Control Input');
title('Step Inputs: Interceptors (Blue) vs Fins (Red)');
legend('Interceptors (u)', 'Fins (f)', 'Location', 'best');
grid on;

% --- Bottom Plot: The Output (Effect) ---
ax2 = subplot(2, 1, 2);
plot(t_plot, y, 'k', 'LineWidth', 1.5);
ylabel('Pitch Angle (y)');
xlabel('Time (seconds)');
title('System Response: Pitch');
grid on;

% Link axes so zooming in on one plot zooms the other
linkaxes([ax1, ax2], 'x');

% %% PRINT INSTRUCTIONS
fprintf("\nThe next hypothesis we have is that it is possible to decopuple the MIMO system into a SISO system.\n" + ...
    "Firstly we need to evaluate wether or not the fins affect the pitch angle. We do this by looking at the stepresponse for\n" + ...
    "both interceptors and fins. This was provided as a system identification test in the dataset. The result can be seen in\n" + ...
    "Figure 5.\n" + ...
    "\n While the result is not super clear and hides behinde the noise. We think it is possible to see that the interceptors\n" + ...
    "affect the pitch but not the fins. Our conclusion is that it is possible to decouple the two.\n" + ...
    "\nPress Enter to continue")
pause()
fprintf("\n_____________________________________________________________________________________________________________________")


%% SECTION 7: MODELING & VALIDATION
% ---------------------------------------------------------

% --- A. Wave Model & Pre-Whitening (The "Filter" Approach) ---
% Find noise in the FULL dataset (when inputs were constant)
% Adjust time window based on your visual inspection of the raw plot
idx_noise = t_uniform > 1360 & t_uniform < 1490; 

if sum(idx_noise) > 100
    fprintf('Modeling Wave Noise from %.2fs to %.2fs...\n', ...
        t_uniform(find(idx_noise,1,'first')), t_uniform(find(idx_noise,1,'last')));
    
    y_noise_full = detrend(y_pitch(idx_noise), 'constant');
    data_noise = iddata(y_noise_full(:), [], Ts);
    
    % Train AR model on the noise
    wave_model = ar(data_noise, 4);
    
    % Pre-Whiten the Input and Output using the inverse noise filter
    A_poly = wave_model.A; 
    y_w = filter(A_poly, 1, data_pitch.y);
    u_w = filter(A_poly, 1, data_pitch.u);
    
    % Create Whitened Dataset (discard transient start)
    data_whitened = iddata(y_w(50:end), u_w(50:end), Ts);
    
    % Identify Plant using Output Error (OE) on whitened data
    sys_whitened = oe(data_whitened, [2 2 1]);
else
    warning('Not enough noise data found for pre-whitening. Skipping.');
    sys_whitened = [];
end

% Box-Jenkins
sys_bj = bj(data_pitch, [2 2 2 2 1]); 
%sys_bj = bj(data_pitch, [2 5 5 2 1]); 

% ARMAX 
sys_armax = armax(data_pitch, [2 2 5 1]);

% ---------------------------------------------------------
%% VALIDATION TESTS
% ---------------------------------------------------------

% --- TEST 1: POLE-ZERO SEPARATION CHECK ---
figure('Name', 'Hypothesis 5: Physics vs Noise Separation'); clf;

pzmap(sys_bj); 
hold on;
%Extract and Plot the NOISE Poles
sys_bj('')
sys_noise = sys_bj('noise'); 
[p_noise, z_noise] = pzmap(sys_noise);

% Manually plot them as Red X's (Poles) and Red O's (Zeros)
% We use 'HandleVisibility','off' so they don't mess up the legend logic if you add one later
plot(real(p_noise), imag(p_noise), 'rx', 'MarkerSize', 5, 'LineWidth', 1);
plot(real(z_noise), imag(z_noise), 'ro', 'MarkerSize', 5, 'LineWidth', 1);

% 3. Formatting
title('Box-Jenkins: Plant Poles (Blue) vs Noise Poles (Red)');
% Manually creating a legend because iopzmap handles are tricky
legend('Plant Poles', 'Plant Zeros', 'Noise Poles (Waves)', 'Noise Zeros');
grid on;

axis equal;

fprintf("Figure 6 shows the Pole-Zero map for a box-jenking model. \n\n" + ...
    "We can see that the plant model shares its poles with some of the process models poles. This\n" + ...
    "is likely the vessels ressonance frequancy. If we think about the waves as an force that excites the\n" + ...
    "vessels pitch dynamics it will start to resonate. We belive that it is reasonable that both the interceptors\n" + ...
    "and the waves puts the system into oscillation. It is then rasonable that both the disturbance model and the\n" + ...
    "processmodel models the resonance frequancy. Thís indicates that we can use a simpler ARMAX model instead since\n" + ...
    "that model assumes that both procces and disturbance model shares poles." + ...
    "\n" + ...
    "\nPress Enter to continue");
pause()
fprintf("\n_____________________________________________________________________________________________________________________")


% --- TEST 2: Simulation vs. Reality ---
if exist('data_step', 'var')
    figure('Name', 'Validation: Simulation vs Noisy Data'); clf;
 
    plot(data_step.y, 'Color', [0.7 0.7 0.7], 'LineWidth', 1); 
    hold on;
    
    opt = simOptions('InitialCondition', 'z'); % Start from zero/equilibrium
    
    % Simulate Whitened OE
    y_sim_oe = sim(sys_whitened, data_step.u, opt);
    plot(y_sim_oe, 'g', 'LineWidth', 2);
    
    % Simulate Box-Jenkins
    opt_c = compareOptions('InitialCondition', 'z');
    compare(data_step, sys_whitened, sys_bj, sys_armax, opt_c)
    hold on
    y_sim_bj = sim(sys_bj, data_step.u, opt);
    y_waves_est = data_step.y - y_sim_bj;
    
    % Simulate ARMAX
    y_sim_armax = sim(sys_armax, data_step.u, opt);    
    legend('Measured pitch', 'Whitened OE (Sim)', 'Box-Jenkins (Sim)', 'ARMAX (Sim)', 'removed input dynamics (Only waves)');
    grid on;

    figure;
    plot(data_step.SamplingInstants, data_step.y);
    hold on
    plot(data_step.SamplingInstants, y_waves_est);
    title('The Subtracted Result (Estimated Waves)');
    legend('Measured pitch', 'removed input dynamics (Only waves)');
    ylabel('Amplitude');
    grid on;
    
    fprintf("TODO explain");
else
    warning('data_step not found. Skipping validation.');
end
% --- TEST 3: RESIDUAL WHITENESS CHECK ---
% If the Box-Jenkins model is good, the residuals should be random (White Noise).
figure('Name', 'BJ Residuals'); clf;
resid(sys_bj, data_pitch, 200); 
title('Box-Jenkins Residuals (Check for Flat Autocorrelation)');

figure('Name', 'ARMAX Residuals'); clf;
resid(sys_armax, data_pitch, 200); 
title('Box-Jenkins Residuals (Check for Flat Autocorrelation)');

fprintf("TODO explainn");
