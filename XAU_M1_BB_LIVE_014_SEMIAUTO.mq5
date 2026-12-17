//+------------------------------------------------------------------+
//| XAU_M1_BB_LIVE_014_SEMIAUTO.mq5                                    |
//+------------------------------------------------------------------+
//| New semi-automatic model (2026-12-06), per user request. Detects   |
//| the same "double-BB touch" signal candle used across 001/011/013   |
//| (BB(20,2) on PRICE_CLOSE AND BB(4,4) on PRICE_OPEN both touched on  |
//| the same side by one candle), but does NOT auto-decide direction.  |
//| Instead it arms two on-chart buttons (BUY/SELL) for exactly the    |
//| ONE bar immediately following the signal candle; the user looks at |
//| the chart and clicks whichever direction they judge correct. If    |
//| neither button is clicked before that bar closes, the signal       |
//| expires and the buttons disappear until the next double-BB touch.  |
//|                                                                    |
//| EXIT STRUCTURE (per explicit user confirmation, 2026-12-06):        |
//| - NO initial stop-loss at all -- the position is fully unprotected  |
//|   from entry until the 0.5R trigger arms (user's own choice,        |
//|   explicitly confirmed aware of the unlimited-downside risk this    |
//|   implies if price never reaches +0.5R in the trade's favor).       |
//| - R = the signal candle's BODY size only (|close-open|, NOT the     |
//|   high-low wick range), in price points. Fixed at signal time,      |
//|   unaffected by anything that happens after.                        |
//| - TrailArmR=0.5 is a TRIGGER, not a hard take-profit: once the       |
//|   position's favorable excursion first reaches 0.5R, a trailing SL  |
//|   arms and continuously follows the best price reached so far at    |
//|   TrailDistanceR=0.01R behind it (ratchet -- only ever tightens,     |
//|   same continuous-trail convention as 001/012/013's                 |
//|   TrailTPDistanceR). Price can run well past 0.5R; the position     |
//|   only closes when it pulls back 0.01R from its best point.         |
//+------------------------------------------------------------------+
#property strict

#include <Trade\Trade.mqh>
CTrade trade;

#define EA_BUILD_TAG "BUILD 2026-12-17-a (log filename now includes MagicNumber, so multi-timeframe instances don't collide on the same log file -- distinct MagicNumber per instance still required for position tracking too)"

input ENUM_TIMEFRAMES Timeframe   = PERIOD_M1; // signal-candle timeframe
input double Lots                = 0.1;  // Lot size
input double TrailArmR           = 0.5;  // Favorable R (signal-candle body multiples) at which the trailing SL first arms (TRIGGER, not a hard TP -- per user request)
input double TrailDistanceR      = 0.01; // Distance maintained between the best price reached and the trailing SL, in R, once armed (per user request, matches 001/012/013's TrailTPDistanceR convention)
input ulong  MagicNumber         = 95016140; // Magic number -- MUST be set to a DIFFERENT value on each simultaneous instance of this EA (e.g. one on M1, one on M3): sharing a Magic number makes each instance see the other's open position as its own (blocks new signals) AND makes both write to the same log file (one locks the other out, "LOG FILE NOT OPEN" warning)
input int    MaxDeviationPts     = 50;   // Max price deviation (points)
input bool   EnableLiveOrders    = true; // Enable live orders

int hBB20=INVALID_HANDLE, hBB4=INVALID_HANDLE;
datetime last_m1_bar=0;
int f_log=INVALID_HANDLE;

// Pending-signal state: set when a double-BB touch closes. g_sigPending
// controls whether a click can still open a trade from it -- per user
// request (2026-12-07), this now stays true indefinitely (click anytime),
// cleared only when a trade opens from it or a NEWER signal replaces it.
// g_sigAlerting controls ONLY the blink/sound -- that still stops after the
// one bar immediately following the signal candle, same as before.
bool     g_sigPending   = false;
bool     g_sigAlerting  = false;
int      g_sigDir       = 0;        // candle direction of the signal candle itself (+1 bull, -1 bear) -- informational only, NOT auto-traded
double   g_sigR         = 0;        // signal candle's body size (price points), frozen at signal time
datetime g_sigValidBar  = 0;        // open time of the ONE bar during which the buttons blink/alert

// Open-position tracking (single position at a time, like the rest of this project)
ulong    g_posTicket    = 0;
int      g_posDir       = 0;
double   g_posEntry     = 0;
double   g_posR         = 0;
bool     g_posArmed     = false;    // has favorable excursion reached TrailArmR yet?
double   g_posBestPrice = 0;        // best (most favorable) price seen since entry, once armed

#define BTN_BUY  "SEMIAUTO_BTN_BUY"
#define BTN_SELL "SEMIAUTO_BTN_SELL"
#define BTN_LBL  "SEMIAUTO_LBL"

#define CLR_BUY_IDLE    C'0,60,0'
#define CLR_BUY_BRIGHT  clrLime
#define CLR_SELL_IDLE   C'60,0,0'
#define CLR_SELL_BRIGHT clrRed

bool g_blinkOn=false;
uint g_lastAlertMs=0;

// Includes MagicNumber so two instances of this EA (e.g. one on M1, one on
// M3, each with its own MagicNumber as required -- see the Timeframe input
// comment) never collide on the same log file. Two instances sharing a
// MagicNumber would also make each think the other's position is its own
// (CountOurPositions() filters by Magic+Symbol), so a distinct MagicNumber
// per instance is required regardless of logging.
string LogFileName() { return "XAU_M1_BB_LIVE_014_SEMIAUTO_"+IntegerToString((long)MagicNumber)+"_LOG.csv"; }

void Log(string event,string detail="")
{
   Print("XAU_M1_BB_LIVE_014_SEMIAUTO | ",event," | ",detail);
   if(f_log==INVALID_HANDLE)
   {
      f_log=FileOpen(LogFileName(),FILE_READ|FILE_WRITE|FILE_CSV|FILE_ANSI|FILE_SHARE_READ,',');
      if(f_log!=INVALID_HANDLE)
      {
         FileSeek(f_log,0,SEEK_END);
         Print("XAU_M1_BB_LIVE_014_SEMIAUTO | LOG_FILE_REOPENED | writing resumed");
         Comment("");
      }
   }
   if(f_log!=INVALID_HANDLE)
   {
      ResetLastError();
      FileWrite(f_log,TimeToString(TimeCurrent(),TIME_DATE|TIME_SECONDS),event,detail);
      FileFlush(f_log);
      int err=GetLastError();
      if(err!=0)
      {
         Print("XAU_M1_BB_LIVE_014_SEMIAUTO | LOG_WRITE_FAIL | err=",err,
               " -- closing handle, will retry reopen on next Log() call");
         FileClose(f_log);
         f_log=INVALID_HANDLE;
         Comment("XAU_M1_BB_LIVE_014_SEMIAUTO: LOG FILE WRITE FAILED (err="+IntegerToString(err)+") -- trading continues, only file logging is affected. Will keep retrying.");
      }
   }
   else
   {
      Comment("XAU_M1_BB_LIVE_014_SEMIAUTO: LOG FILE NOT OPEN -- check if "+LogFileName()+" is open in another program or set read-only. Trading continues; only file logging is affected. Will keep retrying.");
   }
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

void CreateButtons()
{
   if(ObjectFind(0,BTN_BUY)<0)
   {
      ObjectCreate(0,BTN_BUY,OBJ_BUTTON,0,0,0);
      ObjectSetInteger(0,BTN_BUY,OBJPROP_CORNER,CORNER_LEFT_UPPER);
      ObjectSetInteger(0,BTN_BUY,OBJPROP_XDISTANCE,20);
      ObjectSetInteger(0,BTN_BUY,OBJPROP_YDISTANCE,20);
      ObjectSetInteger(0,BTN_BUY,OBJPROP_XSIZE,100);
      ObjectSetInteger(0,BTN_BUY,OBJPROP_YSIZE,40);
      ObjectSetString(0,BTN_BUY,OBJPROP_TEXT,"BUY");
      ObjectSetInteger(0,BTN_BUY,OBJPROP_COLOR,clrWhite);
      ObjectSetInteger(0,BTN_BUY,OBJPROP_BGCOLOR,CLR_BUY_IDLE);
      ObjectSetInteger(0,BTN_BUY,OBJPROP_FONTSIZE,14);
      ObjectSetInteger(0,BTN_BUY,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,BTN_BUY,OBJPROP_HIDDEN,true);
      ObjectSetInteger(0,BTN_BUY,OBJPROP_ZORDER,100);
      ObjectSetInteger(0,BTN_BUY,OBJPROP_TIMEFRAMES,OBJ_ALL_PERIODS);
   }
   if(ObjectFind(0,BTN_SELL)<0)
   {
      ObjectCreate(0,BTN_SELL,OBJ_BUTTON,0,0,0);
      ObjectSetInteger(0,BTN_SELL,OBJPROP_CORNER,CORNER_LEFT_UPPER);
      ObjectSetInteger(0,BTN_SELL,OBJPROP_XDISTANCE,130);
      ObjectSetInteger(0,BTN_SELL,OBJPROP_YDISTANCE,20);
      ObjectSetInteger(0,BTN_SELL,OBJPROP_XSIZE,100);
      ObjectSetInteger(0,BTN_SELL,OBJPROP_YSIZE,40);
      ObjectSetString(0,BTN_SELL,OBJPROP_TEXT,"SELL");
      ObjectSetInteger(0,BTN_SELL,OBJPROP_COLOR,clrWhite);
      ObjectSetInteger(0,BTN_SELL,OBJPROP_BGCOLOR,CLR_SELL_IDLE);
      ObjectSetInteger(0,BTN_SELL,OBJPROP_FONTSIZE,14);
      ObjectSetInteger(0,BTN_SELL,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,BTN_SELL,OBJPROP_HIDDEN,true);
      ObjectSetInteger(0,BTN_SELL,OBJPROP_ZORDER,100);
      ObjectSetInteger(0,BTN_SELL,OBJPROP_TIMEFRAMES,OBJ_ALL_PERIODS);
   }
   if(ObjectFind(0,BTN_LBL)<0)
   {
      ObjectCreate(0,BTN_LBL,OBJ_LABEL,0,0,0);
      ObjectSetInteger(0,BTN_LBL,OBJPROP_CORNER,CORNER_LEFT_UPPER);
      ObjectSetInteger(0,BTN_LBL,OBJPROP_XDISTANCE,20);
      ObjectSetInteger(0,BTN_LBL,OBJPROP_YDISTANCE,65);
      ObjectSetInteger(0,BTN_LBL,OBJPROP_FONTSIZE,10);
      ObjectSetInteger(0,BTN_LBL,OBJPROP_COLOR,clrYellow);
      ObjectSetInteger(0,BTN_LBL,OBJPROP_HIDDEN,true);
   }
}

// Buttons are ALWAYS visible (idle colors when nothing is pending, so just
// seeing them rendered confirms the EA is alive). Three visual states:
// IDLE (no signal at all), ALERTING (within the one valid bar -- OnTimer()
// blinks it), HELD (bar passed but signal still clickable -- per user
// request, 2026-12-07 -- steady color, no blink/sound, but a click still
// opens a trade using the stored R/dir).
#define VIS_IDLE     0
#define VIS_ALERTING 1
#define VIS_HELD     2

void SetButtonsVisual(int state)
{
   if(state==VIS_IDLE)
   {
      g_blinkOn=false;
      ObjectSetInteger(0,BTN_BUY,OBJPROP_BGCOLOR,CLR_BUY_IDLE);
      ObjectSetInteger(0,BTN_SELL,OBJPROP_BGCOLOR,CLR_SELL_IDLE);
      ObjectSetString(0,BTN_LBL,OBJPROP_TEXT,"014_SEMIAUTO: waiting for double-BB signal...");
   }
   else if(state==VIS_HELD)
   {
      g_blinkOn=false;
      ObjectSetInteger(0,BTN_BUY,OBJPROP_BGCOLOR,clrDarkGoldenrod);
      ObjectSetInteger(0,BTN_SELL,OBJPROP_BGCOLOR,clrDarkGoldenrod);
      ObjectSetString(0,BTN_LBL,OBJPROP_TEXT,"SIGNAL HELD (no more blink/alarm, still clickable anytime): "+
          (g_sigDir==1?"bull":"bear")+" R(body)="+DoubleToString(g_sigR,_Digits));
   }
   else // VIS_ALERTING
   {
      ObjectSetString(0,BTN_LBL,OBJPROP_TEXT,"SIGNAL ARMED: "+(g_sigDir==1?"bull":"bear")+" candle touched both bands | R(body)="+DoubleToString(g_sigR,_Digits)+" | click BUY or SELL NOW");
   }
   ChartRedraw(0);
}

// Stops the blink/sound only -- the signal itself (R/dir) stays usable for
// a click at any later time, per user request. Called when the one valid
// bar ends without a click.
void StopAlerting(string reason)
{
   if(g_sigAlerting) Log("ALERT_STOPPED",reason+" -- signal itself still held and clickable");
   g_sigAlerting=false;
   SetButtonsVisual(VIS_HELD);
}

// Fully clears the signal -- called when a trade opens from it, a dry-run
// click consumes it, or (see CheckForSignal) a newer signal replaces it.
void ClearPendingSignal(string reason)
{
   if(g_sigPending) Log("SIGNAL_CLEARED",reason);
   g_sigPending=false;
   g_sigAlerting=false;
   g_sigDir=0;
   g_sigR=0;
   g_sigValidBar=0;
   SetButtonsVisual(VIS_IDLE);
}

int OnInit()
{
   hBB20=iBands(_Symbol,Timeframe,20,0,2.0,PRICE_CLOSE);
   hBB4 =iBands(_Symbol,Timeframe,4, 0,4.0,PRICE_OPEN);
   if(hBB20==INVALID_HANDLE || hBB4==INVALID_HANDLE)
   {
      Print("XAU_M1_BB_LIVE_014_SEMIAUTO | INIT_FAIL | indicator handle creation failed");
      return INIT_FAILED;
   }
   trade.SetExpertMagicNumber(MagicNumber);
   trade.SetDeviationInPoints(MaxDeviationPts);
   CreateButtons();
   SetButtonsVisual(VIS_IDLE);
   EventSetMillisecondTimer(400);
   Print("XAU_M1_BB_LIVE_014_SEMIAUTO | BUILD | ",EA_BUILD_TAG);
   Alert("XAU_M1_BB_LIVE_014_SEMIAUTO loaded: ",EA_BUILD_TAG);
   Log("START",string(EA_BUILD_TAG)+" | TF="+EnumToString(Timeframe)+" | Lots="+DoubleToString(Lots,2)+
       " | TrailArmR="+DoubleToString(TrailArmR,2)+" TrailDistanceR="+DoubleToString(TrailDistanceR,3)+
       " | MagicNumber="+IntegerToString((long)MagicNumber)+" MaxDeviationPts="+IntegerToString(MaxDeviationPts)+
       " | EnableLiveOrders="+(EnableLiveOrders?"true":"false"));
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   if(f_log!=INVALID_HANDLE){ FileFlush(f_log); FileClose(f_log); }
   if(hBB20!=INVALID_HANDLE) IndicatorRelease(hBB20);
   if(hBB4!=INVALID_HANDLE)  IndicatorRelease(hBB4);
   ObjectDelete(0,BTN_BUY);
   ObjectDelete(0,BTN_SELL);
   ObjectDelete(0,BTN_LBL);
}

// Detects the double-BB touch on the just-closed signal candle (shift 1) and
// arms the buttons for the NEXT bar only. Candle direction is informational
// (shown in the label) -- the user, not this check, decides BUY or SELL.
void CheckForSignal()
{
   double up20[1],lo20[1],up4[1],lo4[1];
   if(CopyBuffer(hBB20,1,1,1,up20)!=1 || CopyBuffer(hBB20,2,1,1,lo20)!=1 ||
      CopyBuffer(hBB4, 1,1,1,up4) !=1 || CopyBuffer(hBB4, 2,1,1,lo4) !=1)
   { Log("SIGNAL_FAIL","indicator buffer read failed"); return; }

   double o=iOpen(_Symbol,Timeframe,1), c=iClose(_Symbol,Timeframe,1);
   double h=iHigh(_Symbol,Timeframe,1), l=iLow(_Symbol,Timeframe,1);

   int sigdir=0;
   if(c>o && h>=up20[0] && h>=up4[0]) sigdir=+1;
   else if(c<o && l<=lo20[0] && l<=lo4[0]) sigdir=-1;
   if(sigdir==0) return;

   // A newer signal always replaces whatever was held (same "latest signal
   // wins" convention as 006's LatestSignalOnly) -- if one was already
   // pending unclicked, it's gone now, replaced by this one.
   if(g_sigPending)
      Log("SIGNAL_REPLACED","old dir="+(g_sigDir==1?"BULL":"BEAR")+" R="+DoubleToString(g_sigR,_Digits)+
          " discarded, never clicked -- new dir="+(sigdir==1?"BULL":"BEAR"));

   g_sigPending=true;
   g_sigAlerting=true;
   g_sigDir=sigdir;
   g_sigR=MathAbs(c-o);
   g_sigValidBar=iTime(_Symbol,Timeframe,0); // the bar that is about to start is the ONE valid bar for blink/sound
   Log("SIGNAL_ARMED","dir="+(sigdir==1?"BULL":"BEAR")+" R(body)="+DoubleToString(g_sigR,_Digits)+
       " validBar="+TimeToString(g_sigValidBar,TIME_DATE|TIME_MINUTES));
   SetButtonsVisual(VIS_ALERTING);
   PlaySound("alert2.wav");
   Alert("014_SEMIAUTO: double-BB signal (",sigdir==1?"BULL":"BEAR",") -- click BUY or SELL (still clickable even after this bar)");
   g_lastAlertMs=GetTickCount();
}

void CheckNewM1Bar()
{
   datetime t=iTime(_Symbol,Timeframe,0);
   if(t==last_m1_bar) return;
   bool firstCall=(last_m1_bar==0);
   last_m1_bar=t;
   if(firstCall) return;

   // If a signal is still alerting, its one valid bar has just ended (we're
   // now on the bar AFTER it) -- stop the blink/sound, but per user request
   // the signal itself stays held and clickable (StopAlerting does NOT
   // clear g_sigPending).
   if(g_sigAlerting && t!=g_sigValidBar)
      StopAlerting("valid bar closed without a click");

   if(CountOurPositions()==0)
      CheckForSignal();
}

void OpenFromSignal(int dir)
{
   if(!g_sigPending){ Log("CLICK_IGNORED","no signal pending"); return; }
   if(CountOurPositions()>0){ Log("CLICK_IGNORED","own-Magic position already exists"); ClearPendingSignal("position already open"); return; }

   MqlTick q; if(!SymbolInfoTick(_Symbol,q)){ Log("CLICK_FAIL","no tick"); return; }
   double ref=(dir==+1 ? q.ask : q.bid);

   if(!EnableLiveOrders)
   {
      Log("DRY_ENTRY",(dir==1?"BUY":"SELL")+string(" @~")+DoubleToString(ref,_Digits)+" R="+DoubleToString(g_sigR,_Digits)+" (EnableLiveOrders=false, no order sent)");
      ClearPendingSignal("dry-run click");
      return;
   }

   // R is embedded in the comment (e.g. "SEMIAUTO_R12.34") because this model
   // carries NO initial SL to reconstruct R from on an EA restart, unlike
   // 012's AdoptOrphanPositions (which derives R from the still-present
   // initial SL) -- see AdoptOrphanPosition() below.
   string cmt="SEMIAUTO_R"+DoubleToString(g_sigR,2);
   bool ok=(dir==+1 ? trade.Buy(Lots,_Symbol,0.0,0.0,0.0,cmt)
                     : trade.Sell(Lots,_Symbol,0.0,0.0,0.0,cmt));
   if(!ok)
   {
      Log("ENTRY_FAIL",(dir==1?"BUY":"SELL")+" retcode="+IntegerToString(trade.ResultRetcode()));
      return;
   }

   g_posTicket=trade.ResultOrder();
   if(g_posTicket==0 || !PositionSelectByTicket(g_posTicket))
   {
      // Fallback: find the just-opened position belonging to us
      for(int i=PositionsTotal()-1;i>=0;i--)
      {
         ulong tk=PositionGetTicket(i);
         if(tk==0 || !PositionSelectByTicket(tk)) continue;
         if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
         if((ulong)PositionGetInteger(POSITION_MAGIC)!=MagicNumber) continue;
         g_posTicket=tk; break;
      }
   }
   g_posDir=dir;
   g_posEntry=PositionGetDouble(POSITION_PRICE_OPEN);
   g_posR=g_sigR;
   g_posArmed=false;
   g_posBestPrice=g_posEntry;

   Log("ENTRY_OK",(dir==1?"BUY":"SELL")+" ticket="+IntegerToString((long)g_posTicket)+" entry="+DoubleToString(g_posEntry,_Digits)+
       " R="+DoubleToString(g_posR,_Digits)+" NO initial SL -- unprotected until TrailArmR="+DoubleToString(TrailArmR,2)+"R");
   ClearPendingSignal("position opened");
}

void OnChartEvent(const int id,const long &lparam,const double &dparam,const string &sparam)
{
   if(id!=CHARTEVENT_OBJECT_CLICK) return;
   if(sparam==BTN_BUY)
   {
      ObjectSetInteger(0,BTN_BUY,OBJPROP_STATE,false);
      OpenFromSignal(+1);
   }
   else if(sparam==BTN_SELL)
   {
      ObjectSetInteger(0,BTN_SELL,OBJPROP_STATE,false);
      OpenFromSignal(-1);
   }
}

// Reconstructs in-memory state for an own-Magic/Symbol position found open
// but currently untracked (g_posTicket==0) -- covers the EA losing its
// global variables (recompile, reattach, timeframe/symbol change, terminal
// restart) after a position opened but before it closed. Unlike 012's
// AdoptOrphanPositions (which derives R from the still-present initial SL),
// this model carries NO initial SL, so R is parsed back out of the
// position's own comment instead (set at entry, see OpenFromSignal).
void AdoptOrphanPosition()
{
   if(g_posTicket!=0) return;
   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong tk=PositionGetTicket(i);
      if(tk==0 || !PositionSelectByTicket(tk)) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC)!=MagicNumber) continue;

      string cmt=PositionGetString(POSITION_COMMENT);
      int p=StringFind(cmt,"_R");
      double R=(p>=0) ? StringToDouble(StringSubstr(cmt,p+2)) : 0.0;
      if(R<=0)
      {
         Log("ORPHAN_ADOPT_FAIL","ticket="+IntegerToString((long)tk)+" can't recover R from comment=\""+cmt+"\" -- this position will NOT be managed (no trailing possible without R). Close it manually if needed.");
         continue;
      }

      g_posTicket=tk;
      g_posDir=(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY)?1:-1;
      g_posEntry=PositionGetDouble(POSITION_PRICE_OPEN);
      g_posR=R;
      double curSL=PositionGetDouble(POSITION_SL);
      g_posArmed=(curSL!=0.0);
      MqlTick q; SymbolInfoTick(_Symbol,q);
      g_posBestPrice=g_posArmed ? (g_posDir==+1?q.bid:q.ask) : g_posEntry;
      Log("ORPHAN_ADOPTED","ticket="+IntegerToString((long)tk)+" dir="+(g_posDir==1?"BUY":"SELL")+
          " entry="+DoubleToString(g_posEntry,_Digits)+" R="+DoubleToString(R,_Digits)+
          " armed="+(g_posArmed?"true":"false")+" (was previously untracked -- EA state was lost and just recovered)");
      return;
   }
}

// Floor under the trail distance so PositionModify can't silently fail by
// requesting an SL closer than the broker's own minimum stop/freeze level.
double MinStopDistancePrice()
{
   long stopLevel=SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL);
   long freezeLevel=SymbolInfoInteger(_Symbol,SYMBOL_TRADE_FREEZE_LEVEL);
   return MathMax(stopLevel,freezeLevel)*_Point;
}

// Continuously manages the one open position: no action at all until
// favorable excursion reaches TrailArmR*R, then trails the SL at
// TrailDistanceR*R behind the best price seen (ratchet, never loosens).
void ManageOpenPosition()
{
   AdoptOrphanPosition();
   if(g_posTicket==0 || !PositionSelectByTicket(g_posTicket)){ g_posTicket=0; return; }

   MqlTick q; if(!SymbolInfoTick(_Symbol,q)) return;
   double cur=(g_posDir==+1 ? q.bid : q.ask); // the side that determines OUR closing price
   double favR=(g_posDir==+1 ? (cur-g_posEntry) : (g_posEntry-cur))/g_posR;
   double minDist=MinStopDistancePrice();

   if(!g_posArmed)
   {
      if(favR>=TrailArmR)
      {
         g_posArmed=true;
         g_posBestPrice=cur;
         double dist=MathMax(TrailDistanceR*g_posR,minDist);
         double sl=cur-g_posDir*dist;
         if(trade.PositionModify(g_posTicket,sl,0.0))
            Log("TRAIL_ARMED","favR="+DoubleToString(favR,3)+" best="+DoubleToString(cur,_Digits)+" sl="+DoubleToString(sl,_Digits)+
                (dist>TrailDistanceR*g_posR?" (floored by broker min-stop-distance)":""));
         else
            Log("TRAIL_ARM_FAIL","retcode="+IntegerToString(trade.ResultRetcode())+" attemptedSL="+DoubleToString(sl,_Digits)+
                " minStopDistance="+DoubleToString(minDist,_Digits));
      }
      return;
   }

   bool improved=(g_posDir==+1 ? (cur>g_posBestPrice) : (cur<g_posBestPrice));
   if(!improved) return;
   g_posBestPrice=cur;
   double dist2=MathMax(TrailDistanceR*g_posR,minDist);
   double newSL=cur-g_posDir*dist2;
   double curSL=PositionGetDouble(POSITION_SL);
   bool slImproves=(curSL==0.0) || (g_posDir==+1 ? (newSL>curSL) : (newSL<curSL));
   if(slImproves)
   {
      if(!trade.PositionModify(g_posTicket,newSL,0.0))
         Log("TRAIL_MODIFY_FAIL","retcode="+IntegerToString(trade.ResultRetcode())+" newSL="+DoubleToString(newSL,_Digits));
   }
}

void OnTradeTransaction(const MqlTradeTransaction &trans,const MqlTradeRequest &request,const MqlTradeResult &result)
{
   if(trans.type!=TRADE_TRANSACTION_DEAL_ADD) return;
   if(!HistoryDealSelect(trans.deal)) return;
   if((ulong)HistoryDealGetInteger(trans.deal,DEAL_MAGIC)!=MagicNumber) return;
   if(HistoryDealGetString(trans.deal,DEAL_SYMBOL)!=_Symbol) return;
   if((long)HistoryDealGetInteger(trans.deal,DEAL_ENTRY)!=DEAL_ENTRY_OUT) return;
   ulong posId=(ulong)HistoryDealGetInteger(trans.deal,DEAL_POSITION_ID);
   if(posId!=g_posTicket) return;

   double profit=HistoryDealGetDouble(trans.deal,DEAL_PROFIT)+HistoryDealGetDouble(trans.deal,DEAL_SWAP)+HistoryDealGetDouble(trans.deal,DEAL_COMMISSION);
   Log("POSITION_CLOSED","outcome="+(profit>0?"WIN":"LOSS")+" profit="+DoubleToString(profit,2)+
       " wasArmed="+(g_posArmed?"true":"false"));
   g_posTicket=0; g_posDir=0; g_posEntry=0; g_posR=0; g_posArmed=false; g_posBestPrice=0;
}

// Blinks the buttons between idle and bright colors while a signal is
// pending, and repeats the sound alert every ~3s so a brief step away from
// the screen doesn't mean missing the one valid bar.
void OnTimer()
{
   if(!g_sigAlerting) return;
   g_blinkOn=!g_blinkOn;
   ObjectSetInteger(0,BTN_BUY, OBJPROP_BGCOLOR,g_blinkOn?CLR_BUY_BRIGHT:CLR_BUY_IDLE);
   ObjectSetInteger(0,BTN_SELL,OBJPROP_BGCOLOR,g_blinkOn?CLR_SELL_BRIGHT:CLR_SELL_IDLE);
   ChartRedraw(0);
   if(GetTickCount()-g_lastAlertMs>=3000)
   {
      PlaySound("alert2.wav");
      g_lastAlertMs=GetTickCount();
   }
}

void OnTick()
{
   CheckNewM1Bar();
   ManageOpenPosition();
}
