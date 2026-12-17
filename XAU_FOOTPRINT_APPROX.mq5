//+------------------------------------------------------------------+
//| XAU_FOOTPRINT_APPROX.mq5                                          |
//+------------------------------------------------------------------+
//| Approximate "volume footprint" indicator (2026-12-17, per user     |
//| request). THIS IS AN APPROXIMATION, NOT A REAL FOOTPRINT CHART:    |
//| retail CFD brokers (this account's gold feed included) do not      |
//| provide genuine Level2/executed-trade-side data, only bid/ask tick  |
//| quotes. Buy/sell pressure per price row is estimated with the        |
//| classic "tick rule": mid-price=(bid+ask)/2, an uptick from the        |
//| previous tick is counted as buy-side volume, a downtick as sell-side,  |
//| a flat tick carries forward the previous tick's direction. Volume      |
//| used is tick volume_real if the symbol provides it (often 0 for FX/     |
//| CFDs), else 1 per tick as an activity proxy. Treat the numbers as an     |
//| estimate of where activity clustered and which side seemed to be        |
//| pushing, not as real order-flow.                                         |
//|                                                                          |
//| Only the last FootprintBars bars (on the CHART's own period) are         |
//| drawn, to keep the object count and CopyTicksRange cost bounded. A       |
//| closed bar is computed once and cached (never repainted); the still-     |
//| forming bar recomputes every tick. Needs the broker's tick history to    |
//| actually reach back FootprintBars bars -- if CopyTicksRange returns      |
//| nothing for an older bar, that bar is just skipped (no row text),        |
//| which is normal if the terminal hasn't downloaded/cached ticks that      |
//| far back yet (Tools > History Center can backfill this for some          |
//| brokers; many only retain a few weeks of tick history at all).           |
//+------------------------------------------------------------------+
#property indicator_chart_window
#property indicator_buffers 1
#property indicator_plots   0
#property strict

input int    FootprintBars   = 15;   // How many recent bars (chart's own period) to draw footprint rows for
input double RowSizePoints   = 50;   // Price-row height, in points (e.g. 50 = $0.50 on XAUUSD at 2-digit pricing)
input int    FontSize        = 7;    // Row text font size
input color  ClrBuyDominant  = clrLime;
input color  ClrSellDominant = clrRed;
input color  ClrNeutral      = clrSilver;
input color  ClrDelta        = clrYellow;
input bool   ShowBarDelta    = true; // Show net (buy-sell) label above each bar's high

double DummyBuffer[]; // unused, MQL5 requires at least one indicator buffer declared

#define OBJ_PREFIX "FPX_"

// Tracks which bar open-times have already been computed+drawn, so closed
// bars are never recalculated (no repaint) and we know what to delete once
// a bar scrolls out of the FootprintBars window.
datetime g_processedBars[];

bool IsProcessed(datetime t)
{
   for(int i=0;i<ArraySize(g_processedBars);i++) if(g_processedBars[i]==t) return true;
   return false;
}

void MarkProcessed(datetime t)
{
   int n=ArraySize(g_processedBars);
   ArrayResize(g_processedBars,n+1);
   g_processedBars[n]=t;
}

// Deletes every FPX_ object stamped with this bar's open time (used both to
// clear a bar that's scrolling out of the window, and to clear the still-
// forming bar before redrawing it fresh each tick).
void DeleteBarObjects(datetime barTime)
{
   string pfx=OBJ_PREFIX+(string)(long)barTime+"_";
   int total=ObjectsTotal(0,0,-1);
   for(int i=total-1;i>=0;i--)
   {
      string nm=ObjectName(0,i,0,-1);
      if(StringFind(nm,pfx)==0) ObjectDelete(0,nm);
   }
}

// Computes and draws the footprint rows for exactly one bar, given its
// [start,end) time range. Returns false if no ticks were available (bar
// left undrawn, e.g. tick history doesn't reach back that far).
bool ComputeAndDrawBar(datetime barTime,datetime rangeStart,datetime rangeEnd,double barHigh,double barLow)
{
   MqlTick ticks[];
   int n=CopyTicksRange(_Symbol,ticks,COPY_TICKS_ALL,(long)rangeStart*1000,(long)rangeEnd*1000);
   if(n<=0) return false;

   double rowStep=RowSizePoints*_Point;
   if(rowStep<=0) return false;

   double rowMin=MathFloor(barLow/rowStep)*rowStep;
   double rowMax=MathCeil (barHigh/rowStep)*rowStep;
   int nRows=(int)MathRound((rowMax-rowMin)/rowStep)+1;
   if(nRows<1 || nRows>2000) return false; // sanity guard against a mis-set RowSizePoints

   double buyVol[]; double sellVol[];
   ArrayResize(buyVol,nRows); ArrayResize(sellVol,nRows);
   ArrayInitialize(buyVol,0); ArrayInitialize(sellVol,0);

   double prevMid=0; int prevDir=0; bool havePrev=false;
   for(int i=0;i<n;i++)
   {
      double bid=ticks[i].bid, ask=ticks[i].ask;
      double mid;
      if(bid>0 && ask>0) mid=(bid+ask)/2.0;
      else if(bid>0) mid=bid;
      else if(ask>0) mid=ask;
      else continue;

      int dir;
      if(!havePrev){ dir=0; havePrev=true; }
      else if(mid>prevMid) dir=+1;
      else if(mid<prevMid) dir=-1;
      else dir=prevDir;
      prevMid=mid; prevDir=dir;
      if(dir==0) continue; // no direction established yet (first tick) -- skip, don't guess

      double vol=(ticks[i].volume_real>0) ? ticks[i].volume_real : 1.0;
      int row=(int)MathRound((mid-rowMin)/rowStep);
      if(row<0) row=0; if(row>nRows-1) row=nRows-1;
      if(dir>0) buyVol[row]+=vol; else sellVol[row]+=vol;
   }

   double totalBuy=0, totalSell=0;
   for(int r=0;r<nRows;r++)
   {
      double b=buyVol[r], s=sellVol[r];
      totalBuy+=b; totalSell+=s;
      if(b<=0 && s<=0) continue; // don't clutter empty rows

      double rowPrice=rowMin+r*rowStep;
      string nm=OBJ_PREFIX+(string)(long)barTime+"_"+(string)r;
      datetime txtTime=(datetime)(barTime+(long)(PeriodSeconds()*0.15)); // nudge into the bar body so it doesn't sit on the open

      if(ObjectFind(0,nm)<0)
         ObjectCreate(0,nm,OBJ_TEXT,0,txtTime,rowPrice);
      else
      {
         ObjectMove(0,nm,0,txtTime,rowPrice);
      }
      color clr=(b>s*1.2)?ClrBuyDominant:((s>b*1.2)?ClrSellDominant:ClrNeutral);
      ObjectSetString (0,nm,OBJPROP_TEXT,DoubleToString(b,0)+"x"+DoubleToString(s,0));
      ObjectSetInteger(0,nm,OBJPROP_COLOR,clr);
      ObjectSetInteger(0,nm,OBJPROP_FONTSIZE,FontSize);
      ObjectSetInteger(0,nm,OBJPROP_ANCHOR,ANCHOR_LEFT);
      ObjectSetInteger(0,nm,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,nm,OBJPROP_HIDDEN,true);
   }

   if(ShowBarDelta)
   {
      string dnm=OBJ_PREFIX+(string)(long)barTime+"_DELTA";
      double delta=totalBuy-totalSell;
      datetime txtTime=(datetime)(barTime+(long)(PeriodSeconds()*0.15));
      double abovePrice=barHigh+rowStep*0.8;
      if(ObjectFind(0,dnm)<0)
         ObjectCreate(0,dnm,OBJ_TEXT,0,txtTime,abovePrice);
      else
         ObjectMove(0,dnm,0,txtTime,abovePrice);
      ObjectSetString (0,dnm,OBJPROP_TEXT,"D"+(delta>=0?"+":"")+DoubleToString(delta,0)); // "D" stands in for Delta -- MQL5 string literals don't support \u escapes
      ObjectSetInteger(0,dnm,OBJPROP_COLOR,ClrDelta);
      ObjectSetInteger(0,dnm,OBJPROP_FONTSIZE,FontSize+1);
      ObjectSetInteger(0,dnm,OBJPROP_ANCHOR,ANCHOR_LEFT);
      ObjectSetInteger(0,dnm,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,dnm,OBJPROP_HIDDEN,true);
   }
   return true;
}

int OnInit()
{
   SetIndexBuffer(0,DummyBuffer,INDICATOR_DATA);
   IndicatorSetString(INDICATOR_SHORTNAME,"Footprint(approx, tick-rule) R="+DoubleToString(RowSizePoints,0)+"pt");
   Print("XAU_FOOTPRINT_APPROX | INIT | FootprintBars=",FootprintBars," RowSizePoints=",RowSizePoints,
         " -- APPROXIMATION ONLY, see file header: tick-rule direction estimate, not real trade-side data");
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   ObjectsDeleteAll(0,OBJ_PREFIX);
}

int OnCalculate(const int rates_total,
                const int prev_calculated,
                const datetime &time[],
                const double &open[],
                const double &high[],
                const double &low[],
                const double &close[],
                const long &tick_volume[],
                const long &volume[],
                const int &spread[])
{
   if(rates_total<2) return 0;

   int firstIdx=MathMax(0,rates_total-FootprintBars);

   // Drop cached state + chart objects for any processed bar that has
   // scrolled out of the current [firstIdx,rates_total-1] window.
   for(int i=ArraySize(g_processedBars)-1;i>=0;i--)
   {
      datetime t=g_processedBars[i];
      bool stillInWindow=false;
      for(int b=firstIdx;b<rates_total;b++) if(time[b]==t){ stillInWindow=true; break; }
      if(!stillInWindow)
      {
         DeleteBarObjects(t);
         int last=ArraySize(g_processedBars)-1;
         g_processedBars[i]=g_processedBars[last];
         ArrayResize(g_processedBars,last);
      }
   }

   for(int i=firstIdx;i<rates_total;i++)
   {
      bool isLastBar=(i==rates_total-1);
      if(!isLastBar && IsProcessed(time[i])) continue; // closed + already drawn -- never repaint

      datetime rangeStart=time[i];
      datetime rangeEnd=isLastBar ? TimeCurrent()+1 : time[i+1];

      if(isLastBar) DeleteBarObjects(time[i]); // forming bar: redraw from scratch every tick
      bool ok=ComputeAndDrawBar(time[i],rangeStart,rangeEnd,high[i],low[i]);

      if(!isLastBar && ok) MarkProcessed(time[i]);
   }

   ChartRedraw(0);
   return rates_total;
}
