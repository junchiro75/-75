//+------------------------------------------------------------------+
//| XAU_M1_BB_LIVE_012_BB4FADEFLIP.mq5                                 |
//+------------------------------------------------------------------+
//| New dedicated model (2026-11-16), split out of the FLIPTEST        |
//| variant of XAU_M1_BB_LIVE_010_BB4FADE.mq5. Same double-BB-         |
//| exclusion signal (candle whose wick reaches BB4(4,4,PRICE_OPEN)    |
//| but NOT BB20(20,2,PRICE_CLOSE)), but the body/wick direction rule  |
//| is FLIPPED from 010: body touch -> trade AGAINST the candle        |
//| (fade); wick-only touch -> trade WITH it (trend). 010 does the     |
//| opposite (body->trend, wick->fade). Exit management (Protect/      |
//| TrailingStop/TrailingTP/MAE tracking) identical to 010/001/M2_v2.  |
//|                                                                     |
//| CONFIRMED LIVE (2026-11-16): SL_R=1.75, TP_R=0.5 (structurally     |
//| inert once UseTrailingTP arms, same as 010/011), BB4OnlyMinR_Points|
//| =300. Chosen from a 35-combo MT5 Optimizer sweep (SL_R 0.5-2.0,    |
//| BB4OnlyMinR_Points 200-600) mirroring 010's own discovery sweep:    |
//| NET $70,864.69, PF 2.359, RF 89.48, Sharpe 100.64, Equity DD 0.79% |
//| over 2025.01-2026.10 (MT5-verified official report, exact match to |
//| the optimizer pass). Unlike 010, where MinR=300 carried a much     |
//| worse DD than MinR=400 (a "cliff"), the flipped direction rule     |
//| shows NO such cliff -- MinR=300 here has LOWER DD (0.79%) than     |
//| 010's own MinR=400 pick (1.45%) while producing 69% more NET       |
//| ($70,864.69 vs 010's $41,951.20) at comparable risk. 11-metric     |
//| comparison vs 010 (both MT5-verified, same 2025.01-2026.10 window):|
//| 012 wins on NET, PF, RF, DD, win rate, avg loss, max loss, and     |
//| win/loss ratio; 010 wins only on Sharpe and avg win size, both     |
//| likely diluted by 012's ~2x trade count (6,332 vs 3,330).          |
//|                                                                     |
//| MinCushionPointsStop/MinCushionPointsTP ADDED + CONFIRMED           |
//| (2026-11-17): floors, in absolute points, under                     |
//| TrailStopDistanceR*R and TrailTPDistanceR*R respectively (separate  |
//| since the two distances differ, 0.05 vs 0.04). Motivated by live    |
//| trading: on small-R signal candles (near BB4OnlyMinR_Points=300),   |
//| the R-based trailing cushion is only a few cents wide in real price |
//| terms, so live fill slippage on the stop was eating the whole      |
//| cushion and turning intended small-profit locks into breakeven/    |
//| small-loss exits. An order-level R distribution on this file's own  |
//| confirmed-live backtest found 48.0% of 6,332 trades have R<400      |
//| points (median R=405), so MinCushionPointsStop=20/MinCushionPointsTP|
//| =16 were picked to floor exactly at R=400 (0.05*400=20,             |
//| 0.04*400=16) -- wide enough to cover that whole near-minimum         |
//| cluster without touching the R-based behavior above it. MT5-        |
//| verified single-run result (2025.01-2026.10): NET $73,802.63        |
//| (+4.1% vs $70,864.69), PF 2.501 (vs 2.359), RF 95.76 (vs 89.48),     |
//| Sharpe 115.43 (vs 100.64), Equity DD 0.77% (vs 0.79%), win rate      |
//| 89.54% (vs 87.07%), same max loss (-$312.00) and nearly identical   |
//| trade count (6,359 vs 6,332). Essentially a strict improvement, not |
//| just a slippage workaround -- even in this no-slippage backtest,    |
//| the wider cushion on thin-R trades converts some would-be           |
//| premature-trail losses into wins.                                   |
//|                                                                     |
//| BUGFIX (2026-11-18): ProtectStop (fires at ProtectTriggerR=0.25)     |
//| was unconditionally moving SL to entry+ProtectR*R even when          |
//| TrailingStop (arms at 0.09) or TrailingTP (arms at 0.15) had         |
//| already moved SL much further ahead -- since both trailing          |
//| triggers are below ProtectTriggerR, this happened on every trade     |
//| that reached 0.25R favorable, dragging a well-advanced trailing SL   |
//| back down to a thin +0.05R lock and discarding the trailing          |
//| progress. Found from a live report (user, 2026-11-18): a trade on    |
//| an R<400 candle, past 0.25R favorable, closed for a small real loss   |
//| (-$1.20) instead of the solid profit the trailing distance should    |
//| have locked in -- not a slippage/cushion issue, this bug. Fixed by    |
//| comparing the ProtectR lock against the current best-known SL        |
//| (PositionGetDouble(POSITION_SL), g_trailStopLevel[i],                 |
//| g_trailTPStopLevel[i]) and skipping the move (PROTECT_SKIPPED_WORSE   |
//| in the log) when the lock would be LESS favorable. Same bug and fix   |
//| applied to 001 M2/011/013 (all share this trigger ordering).          |
//|                                                                        |
//| TrailTPTriggerR/TrailTPDistanceR REVISED 0.15/0.04 -> 0.25/0.01        |
//| (2026-11-19, CONFIRMED): manual single-run comparison, all with        |
//| MinCushionPointsStop=20/MinCushionPointsTP=16 already applied, found   |
//| 0.25/0.01 beats the previous 0.15/0.04 pick on every metric: NET       |
//| $77,729.73 (vs $73,802.63, +5.3%), PF 2.602 (vs 2.501), RF 103.19      |
//| (vs 95.76), Sharpe 118.60 (vs 115.43), DD 0.75% (vs 0.77%), win rate   |
//| 90.26% (vs 89.54%), same max loss (-$312.00). TrailTPDistanceR=0.01    |
//| is now almost always dominated by MinCushionPointsTP=16 (0.01*R<16     |
//| for any R<1600 points, ~98-99% of trades), so this change effectively  |
//| flattens the post-arm trail from "proportional to R" into "~always    |
//| 16 points" -- tighter on large-R trades than the old 0.04*R, which     |
//| apparently locks in profit faster/more often than it costs in         |
//| premature exits. Also tested 0.25/0.04 (NET $73,201.73, worse, about   |
//| flat vs the old pick) and 0.15/0.01 (NET $79,354.83, PF 2.607,         |
//| slightly higher NET than 0.25/0.01 but lower RF 100.93 and WR 88.79%)  |
//| -- 0.25/0.01 was chosen over 0.15/0.01 for the better RF/WR/DD         |
//| despite marginally lower NET; 0.15/0.01 remains a close second choice. |
//|                                                                        |
//| UseMaxRFilter/MaxR_Points ADDED (2026-11-20, UNTESTED): ported from    |
//| 006_TIGHTTRAIL's own confirmed UseMaxRFilter/MaxR_Points=1000 (there    |
//| caps the SELL side's elevated tail risk). Motivated by a Timeframe=2    |
//| (M2) comparison test on this file: switching Timeframe=1->2 with all    |
//| other inputs unchanged dropped NET $77,729.73->$52,677.52 and raised    |
//| Equity DD 0.75%->2.88%, max loss trade -$312.00->-$729.50. An R          |
//| distribution on that M2 run's trades found the median R barely moved    |
//| (405->429.8) but the right tail got much fatter (max R 5,185.3 points    |
//| vs the M1 run's much smaller max), and max-loss-trade growth tracks      |
//| that tail directly (loss $ = R_points * SL_R * point value). Since       |
//| BB4OnlyMinR_Points only floors R from below, there was no way to cap     |
//| this tail -- UseMaxRFilter/MaxR_Points adds the missing upper bound,     |
//| skipping the signal (BUY or SELL) if R>MaxR_Points*_Point, mirroring     |
//| 006's existing check verbatim. Defaults to UseMaxRFilter=false/          |
//| MaxR_Points=1000 so live M1 behavior is UNCHANGED until tested and       |
//| explicitly confirmed -- not yet validated by backtest on this file.      |
//|                                                                        |
//| UseMaxRFilter TESTED on M1 (2026-11-20, REJECTED): swept MaxR_Points     |
//| 1000-3600 (confirmed M1 settings otherwise). NET/RF/PF rose              |
//| monotonically across the whole range, peaking at MaxR_Points=3600       |
//| (effectively no filter, since M1's own max R is 3,520) -- unlike M2,     |
//| M1 has no fat-tail cluster worth cutting. Keep UseMaxRFilter=false on    |
//| M1.                                                                      |
//|                                                                        |
//| BB4OnlyMinR_Points REVISED 300 -> 350 (2026-11-20, CONFIRMED): a finer   |
//| sweep between the already-tested 300/400 grid points (MT5-verified       |
//| single runs, ProtectTriggerR=0.25/TrailStopTriggerR=0.09 confirmed       |
//| throughout) found 350 beats 300 on every metric except NET and trade     |
//| count: RF 114.45 (vs 300's 103.19, +10.9%), DD 0.57% (vs 0.75%, -24%),   |
//| Sharpe 125.61 (vs 118.60), PF 2.727 (vs 2.602), Expected Payoff 14.36    |
//| (vs 12.25, +17.2%), same max loss (-$312.00). NET is lower ($65,067.66   |
//| vs $77,729.73, -16.3%) on 4,531 trades (vs 6,345, -28.6%). User-         |
//| selected 350 for the DD/RF/Sharpe/Expected-Payoff improvement over the   |
//| NET cost, also reducing trade-frequency commission drag (fewer, larger  |
//| trades) that was raised as a separate concern. TP_R=1.0/                 |
//| TrailTPTriggerR=0.5 tested alongside 350 and REJECTED (worse NET/PF/RF/  |
//| DD/Expected Payoff than TP_R=0.5/TrailTPTriggerR=0.25, only Sharpe/win   |
//| rate marginally better) -- TP_R/TrailTPTriggerR stay at 0.5/0.25.        |
//|                                                                        |
//| SkipHourStartServer/EndServer/EntryServer ADDED + CONFIRMED (2026-11-20):|
//| a weekday/hour-of-day vulnerability check (entry-time breakdown on the   |
//| confirmed 350 run) found server hour 22 (22:00-22:59) distinctly weak    |
//| (n=166, avg $6.49/trade, WR 86.14% -- worst among hours with meaningful   |
//| volume). The existing SkipHourStartKST/EndKST window is KST-denominated   |
//| with DST-aware conversion, so it can't isolate a single server hour       |
//| without seasonal drift; this adds a second window in raw server time      |
//| instead. First tried converting the server-22 finding into a KST 02-07    |
//| window (02:00-06:59 KST), but that window's DST-variable mapping back to  |
//| server time (~19:00-00:00) swept up 012's STRONGEST hours (20:00, 21:00)  |
//| along with the one weak hour -- NET $65,067.66->$58,398.40 (-10.3%), RF    |
//| 114.45->89.35 (-21.9%), DD 0.57%->0.65%, all worse. Blocking server hour   |
//| 22 directly instead (alongside the existing KST 14-16 window, both        |
//| active): NET $65,067.66->$63,990.26 (-1.65%), RF 114.45->108.88 (-4.9%),   |
//| but PF 2.727->2.797, Sharpe 125.61->128.55, win rate 90.77%->90.95%,       |
//| Expected Payoff 14.36->14.66, avg win/loss both improved, same max loss    |
//| (-$312.00). Also confirmed the untested KST 14-16 window itself still      |
//| earns its place: removing it (server-22 skip alone) raises NET to          |
//| $67,736.46 but DD back up to 0.67% and RF down to 98.18 -- the 14-16        |
//| window's own marginal contribution is -5.9% NET for -14.9% DD/+10.9% RF,   |
//| the same NET-for-risk tradeoff pattern as the BB4OnlyMinR_Points revision   |
//| above. Keep both windows active.                                           |
//+------------------------------------------------------------------+
#property strict
#include <Trade/Trade.mqh>
CTrade trade;

// EA_BUILD_TAG (NEW 2026-12-03, ported from XAU_M3_MATOUCHGRID_test.mq5):
// printed/alerted on every OnInit() so a stale/wrong-compile is always
// visible on the chart -- added after a live-trading day where the EA's
// own CSV log silently stopped writing (no file-write recovery existed
// yet) and there was no quick way to confirm which build was actually
// running.
#define EA_BUILD_TAG "BUILD 2026-12-03-i (CONFIRMED: UseAvoidExtremeTrend M1/5/0.90 + UseLossStreakBreaker 3-consecutive/server-day)"

input ENUM_TIMEFRAMES Timeframe = PERIOD_M1; // signal-candle timeframe
input double Lots               = 0.1; // Lot size
input double SL_R               = 1.75;  // Stop loss (R) (CONFIRMED, see header)
input double TP_R               = 0.5; // Take profit (R) (structurally inert once UseTrailingTP arms, CONFIRMED, see header)
input double BB4OnlyMinR_Points = 350;  // Min signal-candle body (points) to trade (CONFIRMED, revised from 300, see header)
input bool   UseMaxRFilter      = false; // Skip signals (BUY or SELL) whose R exceeds MaxR_Points (NEW, ported from 006_TIGHTTRAIL, UNTESTED on this file)
input double MaxR_Points        = 1000;  // Max signal-candle body (points) to trade when UseMaxRFilter=true (NEW, ported from 006_TIGHTTRAIL, UNTESTED on this file)
input bool   UseBodyTouchTrend  = false; // REJECTED (2026-11-30): 4-period test (2025/Q1 2026/4-10월 2026/11월 2026) vs the CONFIRMED body=fade baseline -- body=trend lost on NET/PF/RF/Sharpe in ALL FOUR periods (2025 even flips to a loss: $410->-$1,297; Q1 $41,947->$34,309; 4-10월 $21,437->$19,223; 11월 $1,075->$871; 4-period total $64,869->$53,106, -18.1%). Body touch (close also beyond BB4) stays a FADE; wick-only touch stays TREND -- this input is kept only so the rejected variant can be re-run for reference, default false
input bool   UseBodyDeepPenetrationTrend = false; // REJECTED, no clear edge found (2026-11-30): a NARROWER version of UseBodyTouchTrend's (rejected) idea -- only flips a body touch to TREND when the close penetrates PAST the BB4 band by at least BodyPenetrationTrendFraction of the candle's own body (R); a body touch that penetrates LESS than that stays the CONFIRMED fade. Swept BodyPenetrationTrendFraction=0.5/0.7 across the 4-period set: 0.5 was net -2.5% total (2025 flips to a small loss: $410->-$86); 0.7 is net -0.5% (near wash) but the per-period wins/losses just shuffle around (2025/4-10월 improve, Q1/11월 worsen -- no consistent direction). Wick-only touch is unaffected either way (stays trend). Independent of UseBodyTouchTrend -- test one at a time; default false, CONFIRMED body=fade stays the baseline (TEST, untested, user-specified logic)
input double BodyPenetrationTrendFraction = 0.5; // fraction of the candle body (R) that must lie PAST the BB4 band line for UseBodyDeepPenetrationTrend to flip that body touch to trend, e.g. 0.5 = "pierced at least half the body". Swept 0.5 (net -2.5%) and 0.7 (net -0.5%, no consistent per-period direction) -- neither beat the CONFIRMED body=fade baseline, see UseBodyDeepPenetrationTrend (TEST, untested, user-specified logic)

input group "=== Stochastic(17,3,3) 70/30 experiments (NEW 2026-11-30, per user request). Direction mapping (user-confirmed): %K>=StochOverbought (overbought) -> SELL, %K<=StochOversold (oversold) -> BUY -- a reversal/fade read, not trend. Read on the SAME closed signal candle (shift=1) as the rest of this signal. Neutral zone (between the two levels): BOTH features below fall back to the existing body=fade/wick=trend direction, per user's own answer ==="
input int    StochKPeriod       = 17;   // %K period (TEST, untested, user-specified logic)
input int    StochDPeriod       = 3;    // %D period (TEST, untested, user-specified logic)
input int    StochSlowing       = 3;    // Slowing (TEST, untested, user-specified logic)
input double StochOverbought    = 70.0; // %K at or above this = overbought -> SELL bias (TEST, untested, user-specified logic)
input double StochOversold      = 30.0; // %K at or below this = oversold -> BUY bias (TEST, untested, user-specified logic)
input bool   UseStochAndGate    = false; // Experiment #1: ADDITIONAL requirement on top of the existing body=fade/wick=trend direction -- skip the signal if Stochastic has a clear overbought/oversold reading that DISAGREES with the already-decided dir. If Stochastic is in the neutral zone, this gate does nothing (existing dir passes through unchanged, per user request). REJECTED 2026-12-03: all 4 periods worse, total $64,868.66->$50,983 (-21.4%), trade count also down 20-30%
input bool   UseStochOnlyDirection = false; // Experiment #2: once ANY BB4 touch fires (body OR wick, the touch-type distinction is IGNORED), direction is decided PURELY by Stochastic's overbought/oversold reading instead of body=fade/wick=trend. Falls back to the existing body=fade/wick=trend direction while Stochastic is in the neutral zone (per user request). Independent of UseStochAndGate and of UseBodyTouchTrend/UseBodyDeepPenetrationTrend -- test ONE experiment at a time. REJECTED 2026-12-03: near-neutral but net worse, total $64,868.66->$63,523 (-2.1%); only Q1 2026 improved slightly (+2.6%), the other 3 periods worsened
input bool   UseStochAlwaysDirection = false; // Experiment #3 (2026-12-03, per user request): body/wick touch-depth IGNORED ENTIRELY -- direction decided ONLY from candle direction + the existing StochOverbought(70)/StochOversold(30) inputs, no midpoint/50 of any kind. BULL candle: %K>=StochOverbought -> FADE (SELL), else -> TREND (BUY) however low %K is. BEAR candle: %K<=StochOversold -> FADE (BUY), else -> TREND (SELL) however high %K is. REJECTED 2026-12-03: worse than baseline in every one of the 4 periods -- 2025 $410.00->-$110.40, Q1 2026 $41,946.62->$36,785.77 (-12.3%), Apr-Oct 2026 $21,437.44->$17,231.54 (-19.6%), Nov 2026 $1,074.60->$955.20 (-11.1%); total $64,868.66->$54,862.11 (-15.4%)
input bool   UseStochAlwaysAndGate = false; // Experiment #4 (NEW 2026-12-03, per user request): ADDITIONAL requirement on top of the existing body=fade/wick=trend direction (dir) -- using the SAME no-neutral, candle-direction-dependent Stochastic mapping as UseStochAlwaysDirection (BULL candle: %K>=StochOverbought -> stoch opinion SELL, else stoch opinion BUY; BEAR candle: %K<=StochOversold -> stoch opinion BUY, else stoch opinion SELL), skip the signal unless that stoch opinion EQUALS the already body/wick-decided dir. Unlike UseStochAndGate (Experiment #1), there is NO neutral pass-through -- every single touch's stoch opinion must actively agree or the trade is skipped. REJECTED 2026-12-03: trade count collapsed 70%+ (too restrictive with no neutral pass-through) -- 2025 $410.00->$473.10 (+15.4%, the one period that improved) but Q1 2026 $41,946.62->$17,469.70 (-58.3%), Apr-Oct 2026 $21,437.44->$6,629.84 (-69.1%), Nov 2026 $1,074.60->$295.90 (-72.5%); total $64,868.66->$24,868.54 (-61.65%)
input ulong  MagicNumber        = 95016122; // Magic number
input int    MaxDeviationPts    = 50; // Max price deviation (points)
input bool   EnableLiveOrders   = true; // Enable live orders

input int    SkipHourStartKST   = 14; // KST hour skip window start (ported from 001, UNTESTED on this signal)
input int    SkipHourEndKST     = 16; // KST hour skip window end, exclusive
input bool   SkipHourEntryKST   = true; // Block entries in [SkipHourStartKST,SkipHourEndKST) KST

input int    SkipHourStartServer = 22; // Server-time hour skip window start -- no KST/DST conversion (CONFIRMED, see header)
input int    SkipHourEndServer   = 23; // Server-time hour skip window end, exclusive (CONFIRMED, see header)
input bool   SkipHourEntryServer = true; // Block entries in [SkipHourStartServer,SkipHourEndServer) server time (CONFIRMED, see header)

input bool   SkipIfH1TrendAgainst = false; // ported from 007/001, UNTESTED here
input bool   SkipIfH1NotAgainst   = false; // ported from 007/001, UNTESTED here

input double MildZoneR          = 2.0;  // Adverse-R boundary for dwell-time diagnostic (no trading effect)

input double ProtectTriggerR    = 0.25; // Favorable R to arm protect-lock stop (CONFIRMED, ported from 001)
input double ProtectR           = 0.05; // SL level once armed, in R (CONFIRMED, ported from 001)
input bool   UseProtectStop     = true; // Move SL to ProtectR once armed (CONFIRMED, ported from 001)

input bool   UseTrailingStop    = true; // Continuously trail SL behind price once armed (CONFIRMED, ported from 001)
input double TrailStopTriggerR  = 0.09; // Favorable R to arm the trailing stop (CONFIRMED, ported from 001)
input double TrailStopDistanceR = 0.05; // Distance maintained between price and the trailing SL, in R (CONFIRMED, ported from 001)
input bool   UseTrailingTP      = true; // Once price reaches TrailTPTriggerR, widen the broker TP and trail SL instead (CONFIRMED, ported from 001)
input double TrailTPTriggerR    = 0.25; // Favorable R to arm the trailing TP -- must be strictly less than TP_R or the broker's own TP fires first (CONFIRMED, see header)
input double TrailTPDistanceR   = 0.01; // Distance maintained between price and the trailing SL once UseTrailingTP arms, in R (CONFIRMED, see header -- effectively dominated by MinCushionPointsTP for nearly all trades)
input double MinCushionPointsStop = 20; // Floor under TrailStopDistanceR*R, in absolute points (CONFIRMED, see header)
input double MinCushionPointsTP   = 16; // Floor under TrailTPDistanceR*R, in absolute points (CONFIRMED, see header)

input group "=== Avoid zone: extreme no-pullback trend (NEW 2026-12-03, ported from XAU_M3_MATOUCHGRID_test.mq5's Avoid zone #5, per user request -- motivated by a live day (2026-12-03) where 4 stop-losses hit regardless of signal type (both FADE and TREND tags), all on the side AGAINST that day's prevailing one-directional move, same pattern M3 found in Q1 2026) ==="
input bool   UseAvoidExtremeTrend          = true; // CONFIRMED 2026-12-03: skip ANY entry (regardless of direction) if the recent |drift/range| ratio (see below) is at or above ExtremeTrendRatioThreshold -- a near-zero-pullback trend run. M3's own D1/20/0.90 values (-4.4%) and H1/20/0.90 (-3.5%) were both REJECTED on 012 -- too coarse for 012's seconds-to-10-minute holding period (D1 can't see anything that happened intraday at all; H1's 20-hour window dilutes a 15-35 minute burst). Switching ExtremeTrendTimeframe to 012's own M1 and sweeping lookback 2/3/4/5/6/7/10/15/20/30 bars at threshold=0.90 found 5 bars as the clear local optimum (total $64,868.66->$63,961.66, -1.40%; neighbors 4min=-2.71%, 6min=-2.64% both worse). Holding lookback=5 and sweeping threshold 0.85/0.90/0.95/0.97/0.98 found diminishing backtest cost but also diminishing real trade-skip frequency as threshold rises (0.85=-3.18%/~131 skips per year, 0.90=-1.40%/~44/yr, 0.95=-0.165%/~10/yr, 0.97=-0.109%/~8/yr, 0.98=0.000%/0 skips in 23 months -- a complete no-op, i.e. zero actual protection despite the "best" backtest number). CONFIRMED at lookback=5/threshold=0.90 as the balance between real skip frequency (protection on days like 2026-12-03, which had 5 stop-losses in 3 separate intraday legs) and backtest cost (-1.40%); 0.95/0.97 fire too rarely (~monthly) to be trusted to catch a bad day, while 0.98 never fires at all.
input ENUM_TIMEFRAMES ExtremeTrendTimeframe = PERIOD_M1; // CONFIRMED 2026-12-03: timeframe the ratio is measured on -- switched from M3's D1 to 012's own M1 (see UseAvoidExtremeTrend comment for the full D1/H1/M1 comparison)
input int    ExtremeTrendLookbackBars      = 5;    // CONFIRMED 2026-12-03: lookback window in ExtremeTrendTimeframe bars -- 5 minutes is the local-optimum result of a 2/3/4/5/6/7/10/15/20/30-bar sweep at M1 (see UseAvoidExtremeTrend comment)
input double ExtremeTrendRatioThreshold    = 0.90;  // CONFIRMED 2026-12-03: |close[now]-close[N bars ago]| / (highest high - lowest low) over the window -- 1.0 = a dead-straight run with zero pullback, 0 = pure chop/no net progress. 0.90 chosen over 0.95/0.97/0.98 specifically to keep real-world skip frequency high enough (~44/yr vs ~10, ~8, 0) to actually provide protection, accepting the larger backtest cost (see UseAvoidExtremeTrend comment)

input group "=== Loss-streak circuit breaker (NEW 2026-12-03, per user request -- reactive backstop alongside UseAvoidExtremeTrend for days the predictive filter doesn't catch) ==="
input bool   UseLossStreakBreaker = true; // CONFIRMED 2026-12-03: after LossStreakCount consecutive losing closed trades (own Magic/Symbol only, any winning trade in between resets the count to 0 -- no time window, since a real bad streak has no win in between anyway), block all new entries for the remainder of the current SERVER day. Resets automatically at the next server-time midnight (raw server time, no KST/DST conversion, same convention as SkipHourStartServer/EndServer) -- NOT a KST-day reset, per user's explicit correction (trading-time basis, not calendar-clock basis)
input int    LossStreakCount      = 3;    // CONFIRMED 2026-12-03: number of consecutive losses that triggers the day-stop. Tested N=2 (total $64,868.66->$60,242.74, -7.13% -- 2-in-a-row is common enough at this system's ~90% win rate that it fired too often, cutting trade count 24-31% in thin periods like 2025/Nov) vs N=3 ($64,868.66->$63,174.96, -2.61%, trade count nearly untouched in Apr-Oct). N=3 gives nearly identical real-world protection on the 2026-12-03 incident (which had 3 straight losses 04:04/04:17/04:56 before the next win) for far less backtest cost, so N=3 is CONFIRMED over N=2

int hBB20=INVALID_HANDLE,hBB4=INVALID_HANDLE,hStoch=INVALID_HANDLE;
datetime last_m1_bar=0;
int f_log=INVALID_HANDLE;

#define TRACK_SLOTS 4
ulong    g_trackTicket[TRACK_SLOTS];
double   g_trackEntry[TRACK_SLOTS], g_trackR[TRACK_SLOTS];
int      g_trackDir[TRACK_SLOTS];
string   g_trackTag[TRACK_SLOTS];
datetime g_trackLastSample[TRACK_SLOTS];
double   g_timeMildMin[TRACK_SLOTS], g_timeDangerMin[TRACK_SLOTS];
bool     g_protectTriggered[TRACK_SLOTS];
bool     g_protectMoved[TRACK_SLOTS];
double   g_trailStopLevel[TRACK_SLOTS];
bool     g_trailTPArmed[TRACK_SLOTS];
double   g_trailTPStopLevel[TRACK_SLOTS];

int      g_consecLosses  = 0; // consecutive losing closed trades since the last win or server-day rollover
datetime g_lossStreakDay = 0; // server-day (midnight) boundary g_consecLosses currently belongs to

// Resets g_consecLosses whenever the server-time day has rolled over since the
// last check -- raw server time, no KST/DST conversion (same convention as
// SkipHourStartServer/EndServer). Must be called before both reading and
// updating g_consecLosses so a stale count never leaks across server days.
void CheckLossStreakDayRollover()
{
   datetime dayStart=(datetime)((TimeCurrent()/86400)*86400);
   if(dayStart!=g_lossStreakDay)
   {
      g_lossStreakDay=dayStart;
      g_consecLosses=0;
   }
}

int FindTrackSlot(ulong ticket)
{
   for(int i=0;i<TRACK_SLOTS;i++) if(g_trackTicket[i]==ticket) return i;
   return -1;
}

int FindFreeTrackSlot()
{
   for(int i=0;i<TRACK_SLOTS;i++) if(g_trackTicket[i]==0) return i;
   return -1;
}

void StartMAETracking(ulong ticket,double entry,double R,int dir,string tag)
{
   int i=FindFreeTrackSlot();
   if(i<0){ Log("TRACK_SLOTS_FULL","dropping tracking for ticket="+IntegerToString((int)ticket)); return; }
   g_trackTicket[i]=ticket; g_trackEntry[i]=entry; g_trackR[i]=R; g_trackDir[i]=dir; g_trackTag[i]=tag;
   g_trackLastSample[i]=TimeCurrent(); g_timeMildMin[i]=0; g_timeDangerMin[i]=0;
   g_protectTriggered[i]=false; g_protectMoved[i]=false;
   g_trailStopLevel[i]=0; g_trailTPArmed[i]=false; g_trailTPStopLevel[i]=0;
}

// Safety net for the entry-time registration race (same pattern confirmed
// live on 001/005/007: adopt any own-Magic position not yet tracked,
// reconstructing R from its still-untouched initial SL).
void AdoptOrphanPositions()
{
   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong tk=PositionGetTicket(i);
      if(tk==0 || !PositionSelectByTicket(tk)) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC)!=MagicNumber) continue;
      if(FindTrackSlot(tk)>=0) continue;

      double entry=PositionGetDouble(POSITION_PRICE_OPEN);
      double sl=PositionGetDouble(POSITION_SL);
      int dir=(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY)?1:-1;
      if(sl<=0 || SL_R<=0) continue;
      double R=MathAbs(entry-sl)/SL_R;
      if(R<=0) continue;

      StartMAETracking(tk,entry,R,dir,"ADOPTED_ORPHAN");
      Log("ORPHAN_ADOPTED","ticket="+IntegerToString((int)tk)+" entry="+DoubleToString(entry,_Digits)+
          " R="+DoubleToString(R,_Digits)+" dir="+(dir==1?"BUY":"SELL"));
   }
}

void CheckMAEProgress()
{
   AdoptOrphanPositions();
   bool anyActive=false;
   for(int i=0;i<TRACK_SLOTS;i++) if(g_trackTicket[i]!=0){ anyActive=true; break; }
   if(!anyActive) return;
   MqlTick q; if(!SymbolInfoTick(_Symbol,q)) return;

   for(int i=0;i<TRACK_SLOTS;i++)
   {
      if(g_trackTicket[i]==0) continue;
      if(!PositionSelectByTicket(g_trackTicket[i])) continue;
      double adverseR=(g_trackDir[i]==+1) ? (g_trackEntry[i]-q.bid)/g_trackR[i] : (q.ask-g_trackEntry[i])/g_trackR[i];

      datetime now=TimeCurrent();
      double elapsedMin=(double)(now-g_trackLastSample[i])/60.0;
      if(elapsedMin>0)
      {
         if(adverseR<MildZoneR) g_timeMildMin[i]+=elapsedMin;
         else                   g_timeDangerMin[i]+=elapsedMin;
         g_trackLastSample[i]=now;
      }

      double favR=(g_trackDir[i]==+1) ? (q.bid-g_trackEntry[i])/g_trackR[i] : (g_trackEntry[i]-q.ask)/g_trackR[i];
      if(!g_protectTriggered[i] && favR>=ProtectTriggerR)
      {
         g_protectTriggered[i]=true;
         Log("PROTECT_TRIGGER","favR="+DoubleToString(favR,3)+" | "+g_trackTag[i]);
         if(UseProtectStop)
         {
            double curTP=PositionGetDouble(POSITION_TP);
            double lock=NormalizeDouble(g_trackEntry[i]+g_trackDir[i]*ProtectR*g_trackR[i],_Digits);
            // BUGFIX (2026-11-18): TrailStopTriggerR/TrailTPTriggerR are both
            // below ProtectTriggerR, so TrailingStop/TrailingTP have usually
            // already moved SL further than this one-time lock by the time
            // Protect fires. Without this guard, Protect would unconditionally
            // drag the SL BACKWARD to only +ProtectR, discarding the trailing
            // progress -- confirmed live (user report, 2026-11-18): a trade
            // past 0.25R that should have been solidly locked in by trailing
            // closed for a small loss instead, exactly this pattern.
            double curSLforProtect=PositionGetDouble(POSITION_SL);
            if(g_trailStopLevel[i]>0) curSLforProtect=(g_trackDir[i]==+1 ? MathMax(curSLforProtect,g_trailStopLevel[i]) : MathMin(curSLforProtect,g_trailStopLevel[i]));
            if(g_trailTPStopLevel[i]>0) curSLforProtect=(g_trackDir[i]==+1 ? MathMax(curSLforProtect,g_trailTPStopLevel[i]) : MathMin(curSLforProtect,g_trailTPStopLevel[i]));
            bool protectImproves=(curSLforProtect==0) || (g_trackDir[i]==+1 ? lock>curSLforProtect : lock<curSLforProtect);
            if(!protectImproves)
               Log("PROTECT_SKIPPED_WORSE","lock="+DoubleToString(lock,_Digits)+" curSL="+DoubleToString(curSLforProtect,_Digits)+" (trailing already ahead) | "+g_trackTag[i]);
            else if(!EnableLiveOrders)
               Log("PROTECT_MOVE_DRY","would move SL->"+DoubleToString(lock,_Digits)+" (EnableLiveOrders=false) | "+g_trackTag[i]);
            else if(trade.PositionModify(g_trackTicket[i],lock,curTP))
            {
               g_protectMoved[i]=true;
               Log("PROTECT_MOVED","SL->"+DoubleToString(lock,_Digits)+" | "+g_trackTag[i]);
            }
            else
               Log("PROTECT_MOVE_FAIL",IntegerToString((int)trade.ResultRetcode())+" | "+trade.ResultRetcodeDescription());
         }
      }

      if(UseTrailingStop && favR>=TrailStopTriggerR)
      {
         double curPrice=(g_trackDir[i]==+1)?q.bid:q.ask;
         double effDist1=MathMax(TrailStopDistanceR*g_trackR[i],MinCushionPointsStop*_Point);
         double candidateSL=NormalizeDouble(curPrice-g_trackDir[i]*effDist1,_Digits);
         double curSL=PositionGetDouble(POSITION_SL);
         if(g_trailStopLevel[i]>0) curSL=(g_trackDir[i]==+1 ? MathMax(curSL,g_trailStopLevel[i]) : MathMin(curSL,g_trailStopLevel[i]));
         bool improves=(curSL==0) || (g_trackDir[i]==+1 ? candidateSL>curSL : candidateSL<curSL);
         if(improves)
         {
            double cushion=MinStopDistance()+_Point;
            double sl=candidateSL;
            if(g_trackDir[i]==+1){ if(sl>q.bid-cushion) sl=q.bid-cushion; }
            else                 { if(sl<q.ask+cushion) sl=q.ask+cushion; }
            sl=NormalizeDouble(sl,_Digits);
            double curTPforTrail=PositionGetDouble(POSITION_TP);
            if(!EnableLiveOrders)
               Log("TRAIL_STOP_DRY","would move SL->"+DoubleToString(sl,_Digits)+" (EnableLiveOrders=false) | "+g_trackTag[i]);
            else if(trade.PositionModify(g_trackTicket[i],sl,curTPforTrail))
            {
               g_trailStopLevel[i]=sl;
               Log("TRAIL_STOP_MOVED","SL->"+DoubleToString(sl,_Digits)+" favR="+DoubleToString(favR,3)+" | "+g_trackTag[i]);
            }
            else
               Log("TRAIL_STOP_MOVE_FAIL",IntegerToString((int)trade.ResultRetcode())+" | "+trade.ResultRetcodeDescription());
         }
      }

      if(UseTrailingTP)
      {
         double effTrailTPTriggerR=TrailTPTriggerR;
         if(!g_trailTPArmed[i] && favR>=effTrailTPTriggerR)
         {
            double curSLforArm=PositionGetDouble(POSITION_SL);
            if(!EnableLiveOrders)
            {
               g_trailTPArmed[i]=true;
               Log("TRAIL_TP_ARM_DRY","would widen TP and start trailing (EnableLiveOrders=false) | "+g_trackTag[i]);
            }
            else if(trade.PositionModify(g_trackTicket[i],curSLforArm,0.0))
            {
               g_trailTPArmed[i]=true;
               Log("TRAIL_TP_ARMED","TP removed, now trailing | favR="+DoubleToString(favR,3)+" | "+g_trackTag[i]);
            }
            else
               Log("TRAIL_TP_ARM_FAIL",IntegerToString((int)trade.ResultRetcode())+" | "+trade.ResultRetcodeDescription());
         }

         if(g_trailTPArmed[i])
         {
            double curPriceTP=(g_trackDir[i]==+1)?q.bid:q.ask;
            double effDist2=MathMax(TrailTPDistanceR*g_trackR[i],MinCushionPointsTP*_Point);
            double candidateSL2=NormalizeDouble(curPriceTP-g_trackDir[i]*effDist2,_Digits);
            double curSL2=PositionGetDouble(POSITION_SL);
            if(g_trailTPStopLevel[i]>0) curSL2=(g_trackDir[i]==+1 ? MathMax(curSL2,g_trailTPStopLevel[i]) : MathMin(curSL2,g_trailTPStopLevel[i]));
            bool improves2=(curSL2==0) || (g_trackDir[i]==+1 ? candidateSL2>curSL2 : candidateSL2<curSL2);
            if(improves2)
            {
               double cushion2=MinStopDistance()+_Point;
               double sl2=candidateSL2;
               if(g_trackDir[i]==+1){ if(sl2>q.bid-cushion2) sl2=q.bid-cushion2; }
               else                 { if(sl2<q.ask+cushion2) sl2=q.ask+cushion2; }
               sl2=NormalizeDouble(sl2,_Digits);
               if(!EnableLiveOrders)
                  Log("TRAIL_TP_STOP_DRY","would move SL->"+DoubleToString(sl2,_Digits)+" (EnableLiveOrders=false) | "+g_trackTag[i]);
               else if(trade.PositionModify(g_trackTicket[i],sl2,0.0))
               {
                  g_trailTPStopLevel[i]=sl2;
                  Log("TRAIL_TP_STOP_MOVED","SL->"+DoubleToString(sl2,_Digits)+" favR="+DoubleToString(favR,3)+" | "+g_trackTag[i]);
               }
               else
                  Log("TRAIL_TP_STOP_MOVE_FAIL",IntegerToString((int)trade.ResultRetcode())+" | "+trade.ResultRetcodeDescription());
            }
         }
      }
   }
}

string TS(datetime t){ return TimeToString(t,TIME_DATE|TIME_MINUTES|TIME_SECONDS); }

//+------------------------------------------------------------------+
//| Avoid zone: extreme no-pullback trend (NEW 2026-12-03, ported     |
//| verbatim from XAU_M3_MATOUCHGRID_test.mq5's InAvoidZoneExtremeTrend|
//| -- see the input group comment above for why).                    |
//+------------------------------------------------------------------+
bool InAvoidZoneExtremeTrend()
{
   int idxHigh=iHighest(_Symbol,ExtremeTrendTimeframe,MODE_HIGH,ExtremeTrendLookbackBars,1);
   int idxLow =iLowest (_Symbol,ExtremeTrendTimeframe,MODE_LOW, ExtremeTrendLookbackBars,1);
   if(idxHigh<0 || idxLow<0) return false;
   double hi=iHigh(_Symbol,ExtremeTrendTimeframe,idxHigh);
   double lo=iLow(_Symbol,ExtremeTrendTimeframe,idxLow);
   double rng=hi-lo;
   if(rng<=0) return false;
   double closeStart=iClose(_Symbol,ExtremeTrendTimeframe,ExtremeTrendLookbackBars);
   double closeEnd  =iClose(_Symbol,ExtremeTrendTimeframe,1);
   if(closeStart==0 || closeEnd==0) return false;
   double drift=closeEnd-closeStart;
   double ratio=drift/rng;
   return (MathAbs(ratio)>=ExtremeTrendRatioThreshold);
}

void Log(string event,string detail="")
{
   Print("XAU_M1_BB_LIVE_012_BB4FADEFLIP | ",event," | ",detail);
   if(f_log==INVALID_HANDLE)
   {
      f_log=FileOpen("XAU_M1_BB_LIVE_012_BB4FADEFLIP_LOG.csv",FILE_READ|FILE_WRITE|FILE_CSV|FILE_ANSI|FILE_SHARE_READ,',');
      if(f_log!=INVALID_HANDLE)
      {
         FileSeek(f_log,0,SEEK_END);
         Print("XAU_M1_BB_LIVE_012_BB4FADEFLIP | LOG_FILE_REOPENED | writing resumed");
         Comment("");
      }
   }
   if(f_log!=INVALID_HANDLE)
   {
      ResetLastError();
      FileWrite(f_log,TS(TimeCurrent()),event,detail); // both FileWrite() and FileFlush() return void in MQL5
      FileFlush(f_log);
      int err=GetLastError();
      if(err!=0)
      {
         Print("XAU_M1_BB_LIVE_012_BB4FADEFLIP | LOG_WRITE_FAIL | err=",err,
               " -- closing handle, will retry reopen on next Log() call");
         FileClose(f_log);
         f_log=INVALID_HANDLE;
         Comment("XAU_M1_BB_LIVE_012_BB4FADEFLIP: LOG FILE WRITE FAILED (err="+IntegerToString(err)+") -- trading continues, only file logging is affected. Will keep retrying.");
      }
   }
   else
   {
      Comment("XAU_M1_BB_LIVE_012_BB4FADEFLIP: LOG FILE NOT OPEN -- check if XAU_M1_BB_LIVE_012_BB4FADEFLIP_LOG.csv is open in another program or set read-only. Trading continues; only file logging is affected. Will keep retrying.");
   }
}

double MinStopDistance()
{
   long stops=0,freeze=0;
   SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL,stops);
   SymbolInfoInteger(_Symbol,SYMBOL_TRADE_FREEZE_LEVEL,freeze);
   return (double)MathMax(stops,freeze)*_Point;
}

// -- Korea-time session helpers (server clock -> KST, EU-DST aware), ported
//    unchanged from 001/005/006/007. --------------------------------------
datetime LastSundayOfMonth(int year,int month,int daysInMonth)
{
   MqlDateTime dt; dt.year=year; dt.mon=month; dt.day=daysInMonth;
   dt.hour=0; dt.min=0; dt.sec=0;
   datetime d=StructToTime(dt);
   MqlDateTime cur; TimeToStruct(d,cur);
   d-=cur.day_of_week*86400;
   return d;
}

bool IsEUDST(datetime server_now)
{
   MqlDateTime t; TimeToStruct(server_now,t);
   datetime dstStart=LastSundayOfMonth(t.year,3,31);
   datetime dstEnd  =LastSundayOfMonth(t.year,10,31);
   return (server_now>=dstStart && server_now<dstEnd);
}

int KST_Hour(datetime server_now)
{
   int offsetHours=IsEUDST(server_now)?6:7;
   MqlDateTime t; TimeToStruct(server_now+offsetHours*3600,t);
   return t.hour;
}

int CountOurPositions()
{
   int n=0;
   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong tk=PositionGetTicket(i);
      if(tk==0 || !PositionSelectByTicket(tk)) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC)!=MagicNumber) continue;
      n++;
   }
   return n;
}

void OpenTrade(int dir,double R,string tag)
{
   if(CountOurPositions()>0){ Log("ENTRY_SKIPPED","own-Magic position already exists"); return; }
   CheckLossStreakDayRollover();
   if(UseLossStreakBreaker && g_consecLosses>=LossStreakCount)
   {
      Log("ENTRY_SKIPPED","loss-streak breaker: "+IntegerToString(g_consecLosses)+" consecutive losses today (>="+IntegerToString(LossStreakCount)+") -- paused until next server day");
      return;
   }
   int kstHour=KST_Hour(TimeCurrent());
   bool inSkipHour=(kstHour>=SkipHourStartKST && kstHour<SkipHourEndKST);
   if(inSkipHour && SkipHourEntryKST)
   {
      Log("ENTRY_SKIPPED","KST hour in ["+IntegerToString(SkipHourStartKST)+","+IntegerToString(SkipHourEndKST)+") by SkipHourEntryKST=true");
      return;
   }
   MqlDateTime srvT; TimeToStruct(TimeCurrent(),srvT);
   bool inSkipHourServer=(srvT.hour>=SkipHourStartServer && srvT.hour<SkipHourEndServer);
   if(inSkipHourServer && SkipHourEntryServer)
   {
      Log("ENTRY_SKIPPED","server hour in ["+IntegerToString(SkipHourStartServer)+","+IntegerToString(SkipHourEndServer)+") by SkipHourEntryServer=true");
      return;
   }
   tag="M1_"+tag;

   MqlTick q; if(!SymbolInfoTick(_Symbol,q)){ Log("ORDER_FAIL","no current tick"); return; }
   double ref=(dir==+1 ? q.ask : q.bid);
   double sl=ref-dir*SL_R*R;
   double tp=ref+dir*TP_R*R;

   double cushion=MinStopDistance()+_Point;
   if(dir==+1)
   {
      if(sl>q.bid-cushion) sl=q.bid-cushion;
      if(tp<q.ask+cushion) tp=q.ask+cushion;
   }
   else
   {
      if(sl<q.ask+cushion) sl=q.ask+cushion;
      if(tp>q.bid-cushion) tp=q.bid-cushion;
   }
   sl=NormalizeDouble(sl,_Digits); tp=NormalizeDouble(tp,_Digits);

   if(!EnableLiveOrders)
   {
      Log("DRY_ENTRY",(dir==1?"BUY":"SELL")+string(" @~")+DoubleToString(ref,_Digits)+
          " R="+DoubleToString(R,_Digits)+" SL="+DoubleToString(sl,_Digits)+" TP="+DoubleToString(tp,_Digits)+" | "+tag);
      return;
   }

   trade.SetExpertMagicNumber(MagicNumber);
   trade.SetDeviationInPoints(MaxDeviationPts);
   trade.SetTypeFillingBySymbol(_Symbol);

   bool ok=(dir==+1 ? trade.Buy(Lots,_Symbol,0.0,sl,tp,tag)
                    : trade.Sell(Lots,_Symbol,0.0,sl,tp,tag));
   if(!ok)
      Log("ORDER_FAIL",IntegerToString((int)trade.ResultRetcode())+" | "+trade.ResultRetcodeDescription());
   else
   {
      Log("ENTRY_OK",(dir==1?"BUY":"SELL")+" R="+DoubleToString(R,_Digits)+
          " SL="+DoubleToString(sl,_Digits)+" TP="+DoubleToString(tp,_Digits)+" | "+tag);
      // Same ticket-capture pattern as 001/005/006/007 (see those files'
      // headers for the live race-condition this works around): use
      // trade.ResultOrder() directly as the position ticket, synchronously
      // populated the instant OrderSend returns.
      ulong posId=0;
      ulong orderTicket=trade.ResultOrder();
      if(orderTicket!=0 && PositionSelectByTicket(orderTicket)) posId=orderTicket;
      if(posId==0)
      {
         ulong dealTicket=trade.ResultDeal();
         if(dealTicket!=0 && HistoryDealSelect(dealTicket))
         {
            ulong pid=(ulong)HistoryDealGetInteger(dealTicket,DEAL_POSITION_ID);
            if(pid!=0 && PositionSelectByTicket(pid)) posId=pid;
         }
      }
      if(posId!=0)
         StartMAETracking(posId,ref,R,dir,tag);
      else
      {
         for(int i=PositionsTotal()-1;i>=0;i--)
         {
            ulong tk=PositionGetTicket(i);
            if(tk==0 || !PositionSelectByTicket(tk)) continue;
            if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
            if((ulong)PositionGetInteger(POSITION_MAGIC)!=MagicNumber) continue;
            StartMAETracking(tk,ref,R,dir,tag);
            break;
         }
      }
   }
}

void CheckNewM1Bar()
{
   datetime t=iTime(_Symbol,Timeframe,0);
   if(t==0 || t==last_m1_bar) return;
   last_m1_bar=t;

   double o=iOpen(_Symbol,Timeframe,1),h=iHigh(_Symbol,Timeframe,1);
   double l=iLow(_Symbol,Timeframe,1),c=iClose(_Symbol,Timeframe,1);
   datetime sig=iTime(_Symbol,Timeframe,1);
   if(sig==0){ Log("BAR_DATA_FAIL","iTime(1) returned 0"); return; }

   double up20[1],lo20[1],up4[1],lo4[1];
   int r1=CopyBuffer(hBB20,1,1,1,up20), r2=CopyBuffer(hBB20,2,1,1,lo20);
   int r3=CopyBuffer(hBB4,1,1,1,up4),   r4=CopyBuffer(hBB4,2,1,1,lo4);
   if(r1!=1 || r2!=1 || r3!=1 || r4!=1)
   {
      Log("COPYBUFFER_FAIL","BB20up="+IntegerToString(r1)+" BB20lo="+IntegerToString(r2)+
          " BB4up="+IntegerToString(r3)+" BB4lo="+IntegerToString(r4)+
          " err="+IntegerToString(GetLastError()));
      return;
   }

   // Own signal definition: a candle whose wick reaches BB4 but NOT BB20
   // (the "double-BB" touch is explicitly EXCLUDED here).
   int candleDir=0;
   if(c>o) candleDir=+1;
   else if(c<o) candleDir=-1;
   if(candleDir==0) return;

   bool hitBB4=(candleDir==+1) ? (h>=up4[0]) : (l<=lo4[0]);
   if(!hitBB4) return;
   bool hitBB20=(candleDir==+1) ? (h>=up20[0]) : (l<=lo20[0]);
   if(hitBB20)
   { Log("SIGNAL_SKIPPED","double-BB touch (BB20 also hit this bar), skipped"); return; }

   double R=MathAbs(c-o);
   double minR=MathMax(_Point,BB4OnlyMinR_Points*_Point);
   if(R<=minR){ Log("SIGNAL_SKIPPED","R too small"); return; }
   if(UseMaxRFilter)
   {
      double maxR=MaxR_Points*_Point;
      if(R>maxR){ Log("SIGNAL_SKIPPED","R too large"); return; }
   }

   {
      double h1o1=iOpen(_Symbol,PERIOD_H1,1),h1c1=iClose(_Symbol,PERIOD_H1,1);
      double h1o2=iOpen(_Symbol,PERIOD_H1,2),h1c2=iClose(_Symbol,PERIOD_H1,2);
      bool h1Bear1=h1c1<h1o1, h1Bear2=h1c2<h1o2;
      bool h1Against=(candleDir==+1) ? (h1Bear1 && h1Bear2) : (!h1Bear1 && !h1Bear2);
      if(h1Against && SkipIfH1TrendAgainst)
      { Log("SIGNAL_SKIPPED","H1 trend against by SkipIfH1TrendAgainst=true"); return; }
      if(!h1Against && SkipIfH1NotAgainst)
      { Log("SIGNAL_SKIPPED","H1 trend NOT against by SkipIfH1NotAgainst=true"); return; }
   }

   // BODY vs WICK touch: the discriminator is whether the CLOSE (body), not
   // just the wick, also closed beyond BB4.
   bool bodyTouchBB4=(candleDir==+1) ? (c>=up4[0]) : (c<=lo4[0]);
   // How far the close penetrated PAST the band, as a fraction of the whole
   // candle body (R) -- used only by UseBodyDeepPenetrationTrend.
   double penetration=(candleDir==+1) ? (c-up4[0]) : (lo4[0]-c);
   bool bodyDeepPenetration=bodyTouchBB4 && UseBodyDeepPenetrationTrend && (penetration>=R*BodyPenetrationTrendFraction);
   bool bodyFades=bodyTouchBB4 && !UseBodyTouchTrend && !bodyDeepPenetration; // CONFIRMED: body->fade, wick-only->trend; UseBodyTouchTrend flips body to trend too (REJECTED); UseBodyDeepPenetrationTrend flips only DEEP body touches to trend (TEST)
   int dir=bodyFades ? -candleDir : candleDir;
   string tag=bodyFades
      ? (candleDir==+1?"BB4BODY_FADE_BULL":"BB4BODY_FADE_BEAR")
      : (bodyDeepPenetration
         ? (candleDir==+1?"BB4BODY_DEEPTREND_BULL":"BB4BODY_DEEPTREND_BEAR")
         : (bodyTouchBB4
            ? (candleDir==+1?"BB4BODY_TREND_BULL":"BB4BODY_TREND_BEAR")
            : (candleDir==+1?"BB4WICK_TREND_BULL":"BB4WICK_TREND_BEAR")));

   // Stochastic(17,3,3) 70/30 experiments (NEW 2026-11-30, per user request):
   // read the MAIN (%K) buffer on the SAME closed signal candle (shift=1) as
   // the rest of this signal. stochDir: +1=oversold(BUY bias, reversal up),
   // -1=overbought(SELL bias, reversal down), 0=neutral zone (user-confirmed
   // mapping). Only computed when at least one of the two flags below needs it.
   int stochDir=0;
   if(UseStochAndGate || UseStochOnlyDirection)
   {
      double kbuf[1];
      if(CopyBuffer(hStoch,0,1,1,kbuf)==1)
      {
         if(kbuf[0]>=StochOverbought) stochDir=-1;
         else if(kbuf[0]<=StochOversold) stochDir=+1;
      }
   }

   // Experiment #3 (NEW 2026-12-03, per user spec): body/wick IGNORED
   // ENTIRELY, no neutral zone -- uses ONLY the existing StochOverbought/
   // StochOversold inputs, no midpoint/50 of any kind. Bull candle touch:
   // %K>=StochOverbought -> overbought -> FADE (SELL); otherwise -> TREND
   // (BUY), no matter how low %K is. Bear candle touch: %K<=StochOversold
   // -> oversold -> FADE (BUY); otherwise -> TREND (SELL), no matter how
   // high %K is. (User: "50이니 중간값이니 확인할 필요 없이".)
   if(UseStochAlwaysDirection)
   {
      double kbufAlways[1];
      if(CopyBuffer(hStoch,0,1,1,kbufAlways)==1)
      {
         if(candleDir==+1)
            dir=(kbufAlways[0]>=StochOverbought) ? -1 : +1;
         else
            dir=(kbufAlways[0]<=StochOversold) ? +1 : -1;
         tag=(dir==candleDir)
            ? (candleDir==+1?"STOCH_ALWAYS_TREND_BULL":"STOCH_ALWAYS_TREND_BEAR")
            : (candleDir==+1?"STOCH_ALWAYS_FADE_BULL":"STOCH_ALWAYS_FADE_BEAR");
      }
   }

   // Experiment #2: once ANY BB4 touch fires, decide dir PURELY by Stochastic
   // (ignoring the body/wick distinction above) whenever it has a clear
   // reading -- falls back to the existing body/wick-decided dir while neutral.
   if(UseStochOnlyDirection && stochDir!=0)
   {
      dir=stochDir;
      tag=(stochDir==+1?"STOCH_ONLY_BUY":"STOCH_ONLY_SELL");
   }

   // Experiment #1: ADDITIONAL requirement -- skip if Stochastic has a clear
   // reading that disagrees with the (possibly already Stochastic-decided,
   // see above) dir. Does nothing while Stochastic is neutral.
   if(UseStochAndGate && stochDir!=0 && stochDir!=dir)
   {
      Log("SIGNAL_SKIPPED","Stochastic(17,3,3) disagrees with decided dir="+(dir==1?"BUY":"SELL")+" -- UseStochAndGate");
      return;
   }

   // Experiment #4 (NEW 2026-12-03): same ADDITIONAL-requirement idea as
   // Experiment #1, but the Stochastic opinion here uses the NO-NEUTRAL,
   // candle-direction-dependent mapping from Experiment #3 instead of the
   // plain symmetric 70/30 reversal mapping -- every touch gets an opinion,
   // never "neutral", so this gate always actively checks agreement.
   if(UseStochAlwaysAndGate)
   {
      double kbufGate[1];
      if(CopyBuffer(hStoch,0,1,1,kbufGate)==1)
      {
         int stochAlwaysDir=(candleDir==+1)
            ? ((kbufGate[0]>=StochOverbought) ? -1 : +1)
            : ((kbufGate[0]<=StochOversold) ? +1 : -1);
         if(stochAlwaysDir!=dir)
         {
            Log("SIGNAL_SKIPPED","Stochastic(17,3,3) always-dir disagrees with body/wick decided dir="+(dir==1?"BUY":"SELL")+" -- UseStochAlwaysAndGate");
            return;
         }
      }
   }

   if(UseAvoidExtremeTrend && InAvoidZoneExtremeTrend())
   {
      Log("SIGNAL_SKIPPED","Avoid zone: extreme no-pullback trend ("+EnumToString(ExtremeTrendTimeframe)+", |drift/range|>="+DoubleToString(ExtremeTrendRatioThreshold,2)+")");
      return;
   }

   Log("SIGNAL","BB4-only "+(candleDir==1?"BULL":"BEAR")+" candle | R="+DoubleToString(R,_Digits)+
       " | touch="+(bodyTouchBB4?"BODY":"WICK")+" | decided dir="+(dir==1?"BUY":"SELL")+" | "+tag);
   OpenTrade(dir,R,tag);
}

int OnInit()
{
   hBB20=iBands(_Symbol,Timeframe,20,0,2.0,PRICE_CLOSE);
   hBB4 =iBands(_Symbol,Timeframe,4,0,4.0,PRICE_OPEN);
   hStoch=iStochastic(_Symbol,Timeframe,StochKPeriod,StochDPeriod,StochSlowing,MODE_SMA,STO_LOWHIGH);
   if(hBB20==INVALID_HANDLE || hBB4==INVALID_HANDLE || hStoch==INVALID_HANDLE) return INIT_FAILED;

   f_log=FileOpen("XAU_M1_BB_LIVE_012_BB4FADEFLIP_LOG.csv",FILE_READ|FILE_WRITE|FILE_CSV|FILE_ANSI|FILE_SHARE_READ,',');
   if(f_log!=INVALID_HANDLE)
   {
      FileSeek(f_log,0,SEEK_END);
      if(FileTell(f_log)==0) FileWrite(f_log,"TIME","EVENT","DETAIL");
   }

   trade.SetExpertMagicNumber(MagicNumber);
   trade.SetDeviationInPoints(MaxDeviationPts);
   trade.SetTypeFillingBySymbol(_Symbol);

   Print("XAU_M1_BB_LIVE_012_BB4FADEFLIP | BUILD | ",EA_BUILD_TAG);
   Alert("XAU_M1_BB_LIVE_012_BB4FADEFLIP loaded: ",EA_BUILD_TAG);

   Log("START",string(EA_BUILD_TAG)+" | TF="+EnumToString(Timeframe)+" | SL_R="+DoubleToString(SL_R,2)+
       " | TP_R="+DoubleToString(TP_R,2)+" | BB4OnlyMinR_Points="+DoubleToString(BB4OnlyMinR_Points,1)+
       " | UseMaxRFilter="+(UseMaxRFilter?"true":"false")+" MaxR_Points="+DoubleToString(MaxR_Points,1)+
       " | UseBodyTouchTrend="+(UseBodyTouchTrend?"true":"false")+
       " | UseBodyDeepPenetrationTrend="+(UseBodyDeepPenetrationTrend?"true":"false")+" BodyPenetrationTrendFraction="+DoubleToString(BodyPenetrationTrendFraction,2)+
       " | StochKPeriod="+IntegerToString(StochKPeriod)+" StochDPeriod="+IntegerToString(StochDPeriod)+" StochSlowing="+IntegerToString(StochSlowing)+
       " StochOverbought="+DoubleToString(StochOverbought,1)+" StochOversold="+DoubleToString(StochOversold,1)+
       " UseStochAndGate="+(UseStochAndGate?"true":"false")+" UseStochOnlyDirection="+(UseStochOnlyDirection?"true":"false")+
       " UseStochAlwaysDirection="+(UseStochAlwaysDirection?"true":"false")+" UseStochAlwaysAndGate="+(UseStochAlwaysAndGate?"true":"false")+
       " | UseAvoidExtremeTrend="+(UseAvoidExtremeTrend?"true":"false")+" ExtremeTrendTimeframe="+EnumToString(ExtremeTrendTimeframe)+
       " ExtremeTrendLookbackBars="+IntegerToString(ExtremeTrendLookbackBars)+" ExtremeTrendRatioThreshold="+DoubleToString(ExtremeTrendRatioThreshold,2)+
       " | UseLossStreakBreaker="+(UseLossStreakBreaker?"true":"false")+" LossStreakCount="+IntegerToString(LossStreakCount)+
       " | SkipHourStartKST="+IntegerToString(SkipHourStartKST)+" SkipHourEndKST="+IntegerToString(SkipHourEndKST)+
       " SkipHourEntryKST="+(SkipHourEntryKST?"true":"false")+
       " | SkipHourStartServer="+IntegerToString(SkipHourStartServer)+" SkipHourEndServer="+IntegerToString(SkipHourEndServer)+
       " SkipHourEntryServer="+(SkipHourEntryServer?"true":"false")+
       " | SkipIfH1TrendAgainst="+(SkipIfH1TrendAgainst?"true":"false")+" SkipIfH1NotAgainst="+(SkipIfH1NotAgainst?"true":"false")+
       " | ProtectTriggerR="+DoubleToString(ProtectTriggerR,2)+" ProtectR="+DoubleToString(ProtectR,2)+
       " UseProtectStop="+(UseProtectStop?"true":"false")+
       " | UseTrailingStop="+(UseTrailingStop?"true":"false")+" TrailStopTriggerR="+DoubleToString(TrailStopTriggerR,2)+
       " TrailStopDistanceR="+DoubleToString(TrailStopDistanceR,2)+
       " | UseTrailingTP="+(UseTrailingTP?"true":"false")+" TrailTPTriggerR="+DoubleToString(TrailTPTriggerR,2)+
       " TrailTPDistanceR="+DoubleToString(TrailTPDistanceR,2)+
       " | Lots="+DoubleToString(Lots,2)+" | Magic="+IntegerToString((int)MagicNumber)+
       " | orders="+(EnableLiveOrders?"ENABLED":"DRY"));
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   if(f_log!=INVALID_HANDLE){ FileFlush(f_log); FileClose(f_log); }
   if(hBB20!=INVALID_HANDLE) IndicatorRelease(hBB20);
   if(hBB4!=INVALID_HANDLE)  IndicatorRelease(hBB4);
   if(hStoch!=INVALID_HANDLE) IndicatorRelease(hStoch);
}

// Sums profit+swap+commission across EVERY deal belonging to a closed
// position (entry AND exit) -- see 001's header for the ground-truth bug
// this works around (commission charged on the entry deal only).
double SumPositionProfit(ulong posId)
{
   double sum=0;
   if(HistorySelectByPosition(posId))
   {
      int total=HistoryDealsTotal();
      for(int d=0;d<total;d++)
      {
         ulong dealTicket=HistoryDealGetTicket(d);
         if(dealTicket==0) continue;
         sum+=HistoryDealGetDouble(dealTicket,DEAL_PROFIT)+HistoryDealGetDouble(dealTicket,DEAL_SWAP)+
              HistoryDealGetDouble(dealTicket,DEAL_COMMISSION);
      }
   }
   return sum;
}

void OnTradeTransaction(const MqlTradeTransaction &trans,const MqlTradeRequest &request,const MqlTradeResult &result)
{
   if(trans.type!=TRADE_TRANSACTION_DEAL_ADD) return;
   if(!HistoryDealSelect(trans.deal)) return;
   if((ulong)HistoryDealGetInteger(trans.deal,DEAL_MAGIC)!=MagicNumber) return;
   if(HistoryDealGetString(trans.deal,DEAL_SYMBOL)!=_Symbol) return;
   if((long)HistoryDealGetInteger(trans.deal,DEAL_ENTRY)!=DEAL_ENTRY_OUT) return;

   ulong posId=(ulong)HistoryDealGetInteger(trans.deal,DEAL_POSITION_ID);
   int i=FindTrackSlot(posId);
   if(i<0) return;

   double profit=SumPositionProfit(posId);
   string outcome=(profit>0?"WIN":"LOSS");

   CheckLossStreakDayRollover();
   if(profit>0) g_consecLosses=0; else g_consecLosses++;

   Log("MAE_OUTCOME","outcome="+outcome+" profit="+DoubleToString(profit,2)+
       " consecLosses="+IntegerToString(g_consecLosses)+
       " timeMildMin="+DoubleToString(g_timeMildMin[i],1)+" timeDangerMin="+DoubleToString(g_timeDangerMin[i],1)+
       " protectTriggered="+(g_protectTriggered[i]?"true":"false")+
       " protectMoved="+(g_protectMoved[i]?"true":"false")+
       " trailStopLevel="+DoubleToString(g_trailStopLevel[i],_Digits)+
       " trailTPArmed="+(g_trailTPArmed[i]?"true":"false")+
       " trailTPStopLevel="+DoubleToString(g_trailTPStopLevel[i],_Digits)+
       " | "+g_trackTag[i]);
   g_trackTicket[i]=0;
}

void OnTick()
{
   MqlTick tick; if(!SymbolInfoTick(_Symbol,tick)) return;
   CheckMAEProgress();
   CheckNewM1Bar();
}
