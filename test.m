u = dryer(:, 1);
u = cell2mat(u);
y = cell2mat(dryer(:,2));
Ts = 0.1;
data = iddata(y, u, Ts)