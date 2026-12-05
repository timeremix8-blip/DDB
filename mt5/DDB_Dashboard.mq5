//+------------------------------------------------------------------+
//| DDB_Dashboard.mq5                                                |
//| 더·캔·이·지·추·격·깨 실시간 전광판 (1시간봉 기준)                 |
//| - 종목별 7가지 근거 → 매수 우위 / 매도 우위 / 관망                 |
//| - 종목별 아시아·유럽·뉴욕장 상황 (보조 근거)                       |
//| - MT5 경제 캘린더로 매매 피해야 하는 날 자동 표시                   |
//+------------------------------------------------------------------+
#property copyright   "DDB"
#property version     "1.00"
#property description "더캔이지추격깨 실시간 전광판 (1시간봉)"
#property indicator_chart_window
#property indicator_plots 0

//--- 종목
input string InpSymbols      = "NAS100,XAUUSD,USOIL,EURUSD,USDJPY,BTCUSD"; // 종목 (브로커 심볼명, 쉼표로 구분)
input string InpNames        = "나스닥,골드,오일,유로달러,달러엔,비트코인";  // 표시 이름
input string InpStopPoints   = "100,10,1,0.001,,";                         // 손절 기준 (포인트)
//--- 지표 설정
input int    InpBBPeriod     = 20;     // 볼린저 기간 (20/2)
input double InpBBDev        = 2.0;    // 볼린저 표준편차
input int    InpOneBBPeriod  = 4;      // 원비 볼린저 기간 (4/4)
input double InpOneBBDev     = 4.0;    // 원비 볼린저 표준편차
input int    InpMAFast       = 20;     // 이평선 (짧은)
input int    InpMASlow       = 120;    // 이평선 (긴)
input int    InpATRPeriod    = 14;     // ATR 기간
input int    InpRSIPeriod    = 14;     // RSI 기간 (다이버전스)
//--- 규칙 숫자 기준
input double InpLongBodyATR  = 1.2;    // 장대봉: 몸통 >= ATR x 이 값
input double InpWickRatio    = 0.1;    // 장대봉: 윗꼬리·아랫꼬리 각각 <= 몸통 x 이 값 (꼬리 없음)
input double InpDojiRatio    = 0.1;    // 도지: 몸통 <= 캔들 전체 길이 x 이 값
input int    InpSlopeBars    = 5;      // 20선 각도 계산 봉 수
input double InpFlatAngle    = 15.0;   // 20선 각도가 이 값(도) 미만이면 완만 → 매수도 매도도 아님
input double InpAngleScale   = 5.0;    // 각도 환산 비율 (1봉 가로 = ATR/이 값 세로)
input int    InpTouchLookback= 3;      // 더블비 인정 (최근 몇 봉 안에 나왔는지)
input int    InpSqueezeLookback = 120; // 볼린저 수축 비교 봉 수
input double InpSqueezePct   = 20.0;   // 밴드폭이 최근 하위 % 이하면 수축(좁혀짐)
input int    InpBoxKeepBars  = 72;     // 수축이 끝난 뒤 몇 봉까지 박스로 볼지 (돌파비 없으면)
input double InpNearATR      = 0.5;    // LVP 근접: ATR x 이 값 이내면 저항·지지 근접
input double InpWMTolATR     = 0.5;    // W·M: 두 바닥(꼭지) 높이 차이 <= ATR x 이 값
input double InpWMDepthATR   = 1.0;    // W·M: 넥라인까지 깊이 >= ATR x 이 값
input int    InpWMMaxBars    = 40;     // W·M: 첫 바닥(꼭지)이 최근 몇 봉 안
//--- 피해야 하는 날
input bool   InpUseCalendar  = true;   // MT5 경제 캘린더 사용
input string InpCalCodes     = "interest-rate-decision,cpi,nonfarm-payrolls,initial-jobless-claims,crude-oil"; // 캘린더 이벤트 코드 (일부만 맞아도 됨)
input bool   InpBlockOptExp  = true;   // 옵션 만기 (셋째 금·마지막 금) 차단
input string InpEventDates   = "";     // 직접 지정 날짜 YYYY.MM.DD (쉼표)
//--- 알림·화면
input bool   InpAlert        = true;   // 우위 발생 시 알림 (매매 시간에만)
input bool   InpPush         = false;  // 폰 푸시 알림
input int    InpX            = 10;     // 화면 X 위치
input int    InpY            = 20;     // 화면 Y 위치
input int    InpFontSize     = 9;      // 글자 크기
input string InpFont         = "Malgun Gothic"; // 글꼴

#define PFX  "DDB_"
#define TF   PERIOD_H1   // 1시간봉 고정
#define NSIG 7

//--- 색 (한국식: 매수 빨강, 매도 파랑)
color C_BG    = C'18,18,22';
color C_HEAD  = C'45,45,55';
color C_TXT   = C'225,225,225';
color C_DIM   = C'130,130,140';
color C_BUY   = C'255,80,80';
color C_SELL  = C'70,150,255';
color C_WAIT  = C'240,190,60';
color C_BLOCK = C'200,60,200';

string g_sym[], g_name[], g_stop[], g_last[];
int    g_hBB[], g_hBB4[], g_hMAf[], g_hMAs[], g_hATR[], g_hRSI[];
int    g_n = 0;

//--- 장 (겨울 기준 한국시간, 분)
int    SW[3] = {540, 960, 1410};   // 09:00, 16:00, 23:30
int    SD[3] = {480, 390, 450};    // 길이: ~17:00, ~22:30, ~07:00
string SN[3] = {"아시아", "유럽", "뉴욕"};

//--- 캘린더 캐시
string   g_evToday = "";
string   g_evNext  = "";
datetime g_calAt   = 0;

//+------------------------------------------------------------------+
string Trim(string s) { StringTrimLeft(s); StringTrimRight(s); return s; }

int SplitList(string src, string &out[])
{
   string tmp[];
   int n = StringSplit(src, StringGetCharacter(",", 0), tmp);
   if(n < 0) n = 0;
   ArrayResize(out, n);
   for(int i = 0; i < n; i++) out[i] = Trim(tmp[i]);
   return n;
}

int DayOfWeek(int y, int m, int d)
{
   MqlDateTime t; ZeroMemory(t);
   t.year = y; t.mon = m; t.day = d;
   datetime x = StructToTime(t);
   TimeToStruct(x, t);
   return t.day_of_week;
}

int DaysInMonth(int y, int m)
{
   int dm[12] = {31,28,31,30,31,30,31,31,30,31,30,31};
   if(m == 2 && ((y % 4 == 0 && y % 100 != 0) || y % 400 == 0)) return 29;
   return dm[m - 1];
}

int NthSunday(int y, int m, int n)
{
   int dow = DayOfWeek(y, m, 1);
   int first = 1 + (7 - dow) % 7;
   return first + 7 * (n - 1);
}

// 미국 서머타임: 3월 둘째 일요일 ~ 11월 첫째 일요일
bool IsUSDST(int y, int m, int d)
{
   if(m < 3 || m > 11) return false;
   if(m > 3 && m < 11) return true;
   if(m == 3) return d >= NthSunday(y, 3, 2);
   return d < NthSunday(y, 11, 1);
}

int ServerOffset()
{
   return (int)MathRound((double)(TimeTradeServer() - TimeGMT()) / 1800.0) * 1800;
}

datetime KstToSrv(datetime k, int off) { return k - 9 * 3600 + off; }

//+------------------------------------------------------------------+
//| 화면 객체                                                         |
//+------------------------------------------------------------------+
void Lbl(string id, int x, int y, string txt, color c, int fs = 0, bool bold = false)
{
   string n = PFX + id;
   if(ObjectFind(0, n) < 0)
   {
      ObjectCreate(0, n, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, n, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, n, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
      ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, n, OBJPROP_HIDDEN, true);
   }
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, n, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, n, OBJPROP_TEXT, txt);
   ObjectSetString(0, n, OBJPROP_FONT, bold ? InpFont + " Bold" : InpFont);
   ObjectSetInteger(0, n, OBJPROP_FONTSIZE, fs > 0 ? fs : InpFontSize);
   ObjectSetInteger(0, n, OBJPROP_COLOR, c);
}

void Box(string id, int x, int y, int w, int h, color bg)
{
   string n = PFX + id;
   if(ObjectFind(0, n) < 0)
   {
      ObjectCreate(0, n, OBJ_RECTANGLE_LABEL, 0, 0, 0);
      ObjectSetInteger(0, n, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, n, OBJPROP_BORDER_TYPE, BORDER_FLAT);
      ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, n, OBJPROP_HIDDEN, true);
      ObjectSetInteger(0, n, OBJPROP_BACK, false);
   }
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, n, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, n, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, n, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, n, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, n, OBJPROP_COLOR, C_HEAD);
}

// 이 차트 종목에만: LVP 가로선, 볼린저 수축 박스
void HLine(string id, double price, color c, string tip)
{
   string n = PFX + id;
   if(price <= 0) { ObjectDelete(0, n); return; }
   if(ObjectFind(0, n) < 0)
   {
      ObjectCreate(0, n, OBJ_HLINE, 0, 0, price);
      ObjectSetInteger(0, n, OBJPROP_STYLE, STYLE_DASH);
      ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
   }
   ObjectSetDouble(0, n, OBJPROP_PRICE, price);
   ObjectSetInteger(0, n, OBJPROP_COLOR, c);
   ObjectSetString(0, n, OBJPROP_TOOLTIP, tip);
}

void DrawBox(datetime t1, datetime t2, double hi, double lo, bool active)
{
   string n = PFX + "box";
   if(ObjectFind(0, n) < 0)
   {
      ObjectCreate(0, n, OBJ_RECTANGLE, 0, t1, hi, t2, lo);
      ObjectSetInteger(0, n, OBJPROP_FILL, true);
      ObjectSetInteger(0, n, OBJPROP_BACK, true);
      ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
   }
   ObjectMove(0, n, 0, t1, hi);
   ObjectMove(0, n, 1, t2, lo);
   ObjectSetInteger(0, n, OBJPROP_COLOR, active ? C'70,60,20' : C'40,40,48');
   ObjectSetString(0, n, OBJPROP_TOOLTIP, active ? "볼린저 수축 박스 (돌파비 전 = 횡보, 매매 안 함)" : "박스 돌파됨");
}

//+------------------------------------------------------------------+
//| 피해야 하는 날                                                    |
//+------------------------------------------------------------------+
void LoadCalendar(datetime kst, int off)
{
   if(!InpUseCalendar) { g_evToday = ""; g_evNext = ""; return; }
   if(g_calAt != 0 && kst - g_calAt < 1800) return;   // 30분마다 갱신
   g_calAt = kst;
   g_evToday = ""; g_evNext = "";

   string codes[]; int nc = SplitList(InpCalCodes, codes);
   string today = TimeToString(kst, TIME_DATE);
   datetime nextK = 0;

   MqlCalendarValue v[];
   datetime from = TimeTradeServer() - 86400;
   datetime to   = TimeTradeServer() + 8 * 86400;
   ResetLastError();
   CalendarValueHistory(v, from, to, "US");
   int n = ArraySize(v);
   for(int k = 0; k < n; k++)
   {
      MqlCalendarEvent e;
      if(!CalendarEventById(v[k].event_id, e)) continue;
      bool hit = false;
      for(int j = 0; j < nc; j++)
         if(codes[j] != "" && StringFind(e.event_code, codes[j]) >= 0) { hit = true; break; }
      if(!hit) continue;
      datetime ek = v[k].time - off + 9 * 3600;
      string hm = TimeToString(ek, TIME_MINUTES);
      if(TimeToString(ek, TIME_DATE) == today)
      {
         if(StringFind(g_evToday, e.name) < 0)
            g_evToday += (g_evToday == "" ? "" : ", ") + StringSubstr(hm, 11) + " " + e.name;
      }
      else if(ek > kst && (nextK == 0 || ek < nextK))
      {
         nextK = ek;
         g_evNext = StringSubstr(hm, 5) + " " + e.name;
      }
   }
}

string BlockReason(datetime kst, MqlDateTime &d)
{
   string r = g_evToday;
   string today = TimeToString(kst, TIME_DATE);
   string ds[]; int n = SplitList(InpEventDates, ds);
   for(int i = 0; i < n; i++)
      if(ds[i] != "" && ds[i] == today) r += (r == "" ? "" : ", ") + "지정한 날";
   if(InpBlockOptExp && d.day_of_week == 5)
   {
      if(d.day >= 15 && d.day <= 21) r += (r == "" ? "" : ", ") + "옵션 만기(셋째 금)";
      if(d.day + 7 > DaysInMonth(d.year, d.mon)) r += (r == "" ? "" : ", ") + "BTC 옵션 만기(마지막 금)";
   }
   return r;
}

//+------------------------------------------------------------------+
//| 장 구간                                                           |
//+------------------------------------------------------------------+
struct Sess
{
   datetime startK;
   datetime endK;
   bool     running;
};

void BuildSessions(datetime kst, int shift, Sess &ss[])
{
   MqlDateTime d; TimeToStruct(kst, d);
   datetime mid = kst - (d.hour * 3600 + d.min * 60 + d.sec);
   for(int s = 0; s < 3; s++)
   {
      datetime st = mid + (SW[s] - shift) * 60;
      if(st > kst) st -= 86400;
      ss[s].startK  = st;
      ss[s].endK    = st + SD[s] * 60;
      ss[s].running = kst < ss[s].endK;
   }
}

// 바로 앞 장 (아시아 ← 뉴욕, 유럽 ← 아시아, 뉴욕 ← 유럽) 의 시작 시각
datetime PrevStart(int s, datetime startK, int shift, datetime kst)
{
   int p = (s + 2) % 3;
   MqlDateTime d; TimeToStruct(kst, d);
   datetime mid = kst - (d.hour * 3600 + d.min * 60 + d.sec);
   datetime ps = mid + (SW[p] - shift) * 60 + 86400;
   while(ps >= startK) ps -= 86400;
   return ps;
}

bool GetRange(string sym, datetime fromK, datetime toK, int off,
              double &o, double &h, double &l, double &c)
{
   if(toK <= fromK) return false;
   MqlRates m[];
   int n = CopyRates(sym, PERIOD_M5, KstToSrv(fromK, off), KstToSrv(toK, off) - 1, m);
   if(n <= 0) return false;
   o = m[0].open; c = m[n - 1].close; h = m[0].high; l = m[0].low;
   for(int k = 1; k < n; k++)
   {
      if(m[k].high > h) h = m[k].high;
      if(m[k].low  < l) l = m[k].low;
   }
   return true;
}

// 장별 상황: 방향(시가 대비), 고가·저가 갱신(앞 장 대비), 깨(첫 1시간 돌파)
// kae: +1 위로 깸, -1 아래로 깸, 0 안쪽/아직
string SessionCell(int i, int s, Sess &ss[], int shift, datetime kst, int off, int &kae, color &col)
{
   kae = 0; col = C_DIM;
   string sym = g_sym[i];
   datetime toK = ss[s].running ? kst : ss[s].endK;
   double o, h, l, c;
   if(!GetRange(sym, ss[s].startK, toK, off, o, h, l, c)) return "—";

   string t = "";
   int dir = 0;
   if(c > o) { t += "▲"; dir = 1; } else if(c < o) { t += "▼"; dir = -1; } else t += "–";

   double po, ph, pl, pc;
   datetime ps = PrevStart(s, ss[s].startK, shift, kst);
   int p = (s + 2) % 3;
   if(GetRange(sym, ps, ps + SD[p] * 60, off, po, ph, pl, pc))
   {
      if(h > ph) t += " 고갱";
      if(l < pl) t += " 저갱";
   }

   if(toK >= ss[s].startK + 3600)
   {
      double fo, fh, fl, fc;
      if(GetRange(sym, ss[s].startK, ss[s].startK + 3600, off, fo, fh, fl, fc))
      {
         if(c > fh) { t += " 깨↑"; kae = 1; }
         else if(c < fl) { t += " 깨↓"; kae = -1; }
      }
   }
   t += ss[s].running ? " ●" : "";
   col = dir > 0 ? C_BUY : (dir < 0 ? C_SELL : C_DIM);
   return t;
}

//+------------------------------------------------------------------+
//| 7가지 근거                                                        |
//+------------------------------------------------------------------+
// 반환: 0 정상, -1 데이터 로딩 중
// 더블비 = 종가가 20/2 볼린저와 4/4 볼린저(원비)를 함께 돌파해서 마감
int DoubleB(MqlRates &r[], double &up[], double &lo[], double &u4[], double &l4[], int k)
{
   if(r[k].close > up[k] && r[k].close > u4[k]) return 1;
   if(r[k].close < lo[k] && r[k].close < l4[k]) return -1;
   return 0;
}

int Compute(int i, int kaeSig, int &sig[], string &note,
            bool &noTouch, bool &squeeze, bool &nearRes, bool &nearSup)
{
   ArrayInitialize(sig, 0);
   note = ""; noTouch = false; squeeze = false; nearRes = false; nearSup = false;
   string s = g_sym[i];
   int dg = (int)SymbolInfoInteger(s, SYMBOL_DIGITS);
   int L = InpSqueezeLookback;
   int N = MathMax(150, 2 * L + InpBoxKeepBars + 10);

   MqlRates r[]; ArraySetAsSeries(r, true);
   if(CopyRates(s, TF, 0, N, r) < N) return -1;
   double up[], lo[], md[], u4[], l4[], fa[], sl[], at[], rs[];
   ArraySetAsSeries(up, true); ArraySetAsSeries(lo, true); ArraySetAsSeries(md, true);
   ArraySetAsSeries(u4, true); ArraySetAsSeries(l4, true);
   ArraySetAsSeries(fa, true); ArraySetAsSeries(sl, true); ArraySetAsSeries(at, true);
   ArraySetAsSeries(rs, true);
   if(CopyBuffer(g_hBB[i], 1, 0, N, up) < N) return -1;
   if(CopyBuffer(g_hBB[i], 2, 0, N, lo) < N) return -1;
   if(CopyBuffer(g_hBB[i], 0, 0, N, md) < N) return -1;
   if(CopyBuffer(g_hBB4[i], 1, 0, N, u4) < N) return -1;
   if(CopyBuffer(g_hBB4[i], 2, 0, N, l4) < N) return -1;
   if(CopyBuffer(g_hMAf[i], 0, 0, N, fa) < N) return -1;
   if(CopyBuffer(g_hMAs[i], 0, 0, N, sl) < N) return -1;
   if(CopyBuffer(g_hATR[i], 0, 0, N, at) < N) return -1;
   if(CopyBuffer(g_hRSI[i], 0, 0, N, rs) < N) return -1;
   double atr = at[1];
   if(atr <= 0) return -1;
   double c1 = r[1].close;

   //--- 볼린저 좁혀지는 구간 → 고점·저점 박스, 1시간 돌파비 나오기 전까지 횡보
   int M = L + InpBoxKeepBars + 2;
   double bw[]; ArrayResize(bw, M + L + 1);
   for(int k = 1; k <= M + L && k < N; k++) bw[k] = md[k] > 0 ? (up[k] - lo[k]) / md[k] : 0;
   bool sq[]; ArrayResize(sq, M + 1);
   for(int k = 1; k <= M; k++)
   {
      int below = 0;
      for(int j = k; j < k + L; j++) if(bw[j] <= bw[k]) below++;
      sq[k] = (100.0 * below / L) <= InpSqueezePct;
   }
   int e = -1;
   for(int k = 1; k <= InpBoxKeepBars; k++) if(sq[k]) { e = k; break; }
   if(e > 0)
   {
      int st = e;
      while(st + 1 < M && sq[st + 1]) st++;
      double bh = r[e].high, bl = r[e].low;
      for(int k = e; k <= st; k++) { if(r[k].high > bh) bh = r[k].high; if(r[k].low < bl) bl = r[k].low; }
      int brk = 0;
      for(int k = e - 1; k >= 1; k--)
      {
         int db = DoubleB(r, up, lo, u4, l4, k);
         if((db > 0 && r[k].close > bh) || (db < 0 && r[k].close < bl)) { brk = db; break; }
      }
      if(brk == 0)
      {
         squeeze = true;
         note += "박스 " + DoubleToString(bl, dg) + "~" + DoubleToString(bh, dg) + " ";
      }
      else note += brk > 0 ? "박스 위로 돌파비 " : "박스 아래로 돌파비 ";
      if(s == _Symbol) DrawBox(r[st].time, r[1].time + PeriodSeconds(TF), bh, bl, brk == 0);
   }
   else if(s == _Symbol) ObjectDelete(0, PFX + "box");

   //--- 1. 더: 더블비 (20/2 + 4/4 볼린저 종가 돌파)
   int side = 0, dk = -1;
   for(int k = 1; k <= InpTouchLookback; k++)
   {
      side = DoubleB(r, up, lo, u4, l4, k);
      if(side != 0) { dk = k; break; }
   }
   if(side == 0) { noTouch = true; note += "더블비 없음 "; }
   else if(side == 1)
   {
      bool back = c1 < r[dk].low;           // 더블비 캔들 저가 아래로 → 안으로 회귀
      sig[0] = back ? -1 : 1;
      note += back ? "상단 더블비 회귀 " : "상단 더블비 ";
   }
   else
   {
      bool back = c1 > r[dk].high;
      sig[0] = back ? 1 : -1;
      note += back ? "하단 더블비 회귀 " : "하단 더블비 ";
   }
   //--- 원비 (4/4 볼린저 터치)
   if(r[1].high >= u4[1]) note += "원비↑ ";
   else if(r[1].low <= l4[1]) note += "원비↓ ";

   //--- 2. 캔: 꼬리 없는 장대봉 / 도지
   double body  = MathAbs(r[1].close - r[1].open);
   double range = r[1].high - r[1].low;
   double upW   = r[1].high - MathMax(r[1].open, r[1].close);
   double loW   = MathMin(r[1].open, r[1].close) - r[1].low;
   if(range > 0 && body <= InpDojiRatio * range) note += "도지 ";
   else if(body >= InpLongBodyATR * atr && upW <= InpWickRatio * body && loW <= InpWickRatio * body)
   {
      sig[1] = r[1].close > r[1].open ? 1 : -1;
      note += sig[1] > 0 ? "장대양봉 " : "장대음봉 ";
   }

   //--- 3. 이: 20선 각도 / 아래로 깸
   double perBar = (fa[1] - fa[1 + InpSlopeBars]) / InpSlopeBars;
   double ang = MathArctan(InpAngleScale * perBar / atr) * 180.0 / M_PI;
   note += "20선 " + (ang >= 0 ? "+" : "") + DoubleToString(ang, 0) + "° ";
   if(MathAbs(ang) < InpFlatAngle) note += "(완만) ";
   else if(c1 < fa[1]) { sig[2] = -1; if(r[2].close >= fa[2]) note += "20선 깸 "; }
   else if(ang > 0) sig[2] = 1;

   //--- 스윙 고점·저점 (좌우 2봉)
   int p1 = -1, p2 = -1, q1 = -1, q2 = -1;
   for(int k = 3; k < 80; k++)
   {
      if(p2 < 0 && r[k].low < r[k-1].low && r[k].low < r[k-2].low && r[k].low < r[k+1].low && r[k].low < r[k+2].low)
      { if(p1 < 0) p1 = k; else p2 = k; }
      if(q2 < 0 && r[k].high > r[k-1].high && r[k].high > r[k-2].high && r[k].high > r[k+1].high && r[k].high > r[k+2].high)
      { if(q1 < 0) q1 = k; else q2 = k; }
   }

   //--- 4. 지: LVP = 직전 고점·직전 저점 라인
   double lvpH = q1 > 0 ? r[q1].high : 0, lvpL = p1 > 0 ? r[p1].low : 0;
   if(q1 > 0 && c1 > lvpH) { sig[3] = 1;  note += "직전고점 돌파 "; }
   else if(p1 > 0 && c1 < lvpL) { sig[3] = -1; note += "직전저점 이탈 "; }
   if(q1 > 0 && lvpH > c1 && lvpH - c1 < InpNearATR * atr) nearRes = true;
   if(p1 > 0 && lvpL < c1 && c1 - lvpL < InpNearATR * atr) nearSup = true;
   if(s == _Symbol)
   {
      HLine("lvpH", q1 > 0 ? lvpH : 0, C_SELL, "LVP 직전 고점");
      HLine("lvpL", p1 > 0 ? lvpL : 0, C_BUY,  "LVP 직전 저점");
   }

   //--- 5. 추: 20·120 정배열 / 역배열, 골크·데크
   double diff = fa[1] - sl[1];
   if(MathAbs(diff) >= 0.1 * atr) sig[4] = diff > 0 ? 1 : -1;
   for(int k = 1; k <= 5; k++)
   {
      double a = fa[k] - sl[k], b = fa[k + 1] - sl[k + 1];
      if(a > 0 && b <= 0) { note += "골크 "; break; }
      if(a < 0 && b >= 0) { note += "데크 "; break; }
   }

   //--- 6. 격: RSI 다이버전스 (1시간봉, 종가 마감 기준 · 마감된 봉만)
   int a1 = -1, a2 = -1, b1 = -1, b2 = -1;
   for(int k = 2; k < 80; k++)
   {
      double c = r[k].close;
      if(a2 < 0 && c < r[k-1].close && c < r[k+1].close && c < r[k+2].close && (k < 3 || c < r[k-2].close))
      { if(a1 < 0) a1 = k; else a2 = k; }
      if(b2 < 0 && c > r[k-1].close && c > r[k+1].close && c > r[k+2].close && (k < 3 || c > r[k-2].close))
      { if(b1 < 0) b1 = k; else b2 = k; }
   }
   bool bull = (a1 > 0 && a2 > 0 && a1 <= 10 && r[a1].close < r[a2].close && rs[a1] > rs[a2]);
   bool bear = (b1 > 0 && b2 > 0 && b1 <= 10 && r[b1].close > r[b2].close && rs[b1] < rs[b2]);
   if(bull && !bear) { sig[5] = 1;  note += "상승 다이버 "; }
   if(bear && !bull) { sig[5] = -1; note += "하락 다이버 "; }

   //--- 6-2. 격: W 패턴 (쌍바닥) / M 패턴 (쌍봉) — 넥라인 종가 돌파로 확정
   int wm = 0; double neckW = 0, neckM = 0;
   if(p1 > 0 && p2 > 0 && p2 - p1 >= 3 && p2 <= InpWMMaxBars &&
      MathAbs(r[p1].low - r[p2].low) <= InpWMTolATR * atr)
   {
      neckW = r[p1].high;
      for(int k = p1; k <= p2; k++) if(r[k].high > neckW) neckW = r[k].high;
      if(neckW - MathMin(r[p1].low, r[p2].low) >= InpWMDepthATR * atr)
      {
         bool brk = false;
         for(int k = 1; k < p1 && k <= 10; k++)
            if(r[k].close > neckW && r[k + 1].close <= neckW) { brk = true; break; }
         if(brk && c1 > neckW) { wm = 1; note += "W 확정 "; }
         else if(c1 <= neckW && p1 <= 10) note += "W 형성중(넥 " + DoubleToString(neckW, dg) + ") ";
         else neckW = 0;
      }
      else neckW = 0;
   }
   if(q1 > 0 && q2 > 0 && q2 - q1 >= 3 && q2 <= InpWMMaxBars &&
      MathAbs(r[q1].high - r[q2].high) <= InpWMTolATR * atr)
   {
      neckM = r[q1].low;
      for(int k = q1; k <= q2; k++) if(r[k].low < neckM) neckM = r[k].low;
      if(MathMax(r[q1].high, r[q2].high) - neckM >= InpWMDepthATR * atr)
      {
         bool brk = false;
         for(int k = 1; k < q1 && k <= 10; k++)
            if(r[k].close < neckM && r[k + 1].close >= neckM) { brk = true; break; }
         if(brk && c1 < neckM) { wm = (wm == 1 ? 0 : -1); note += "M 확정 "; }
         else if(c1 >= neckM && q1 <= 10) note += "M 형성중(넥 " + DoubleToString(neckM, dg) + ") ";
         else neckM = 0;
      }
      else neckM = 0;
   }
   if(wm != 0)
   {
      if(sig[5] == 0) sig[5] = wm;
      else if(sig[5] != wm) sig[5] = 0;      // 다이버전스와 반대면 중립
   }
   if(s == _Symbol)
   {
      HLine("neckW", neckW, C_BUY,  "W 넥라인");
      HLine("neckM", neckM, C_SELL, "M 넥라인");
   }

   //--- 7. 깨: 현재 장 시작 1시간 캔들 돌파
   sig[6] = kaeSig;
   return 0;
}

//+------------------------------------------------------------------+
//| 갱신                                                              |
//+------------------------------------------------------------------+
void Update()
{
   int fs  = InpFontSize;
   int rh  = fs * 2 + 6;          // 줄 높이
   int x0  = InpX, y0 = InpY;

   datetime kst = TimeGMT() + 9 * 3600;
   MqlDateTime d; TimeToStruct(kst, d);
   bool dst  = IsUSDST(d.year, d.mon, d.day);
   int shift = dst ? 60 : 0;
   int off   = ServerOffset();
   int m     = d.hour * 60 + d.min;
   int mw    = (m + shift) % 1440;

   Sess ss[3];
   BuildSessions(kst, shift, ss);

   //--- 현재 장
   bool inA = mw >= 540 && mw < 1020;
   bool inE = mw >= 960 && mw < 1350;
   bool inU = mw >= 1410 || mw < 420;
   bool brk = mw >= 420 && mw < 480;
   int act = -1; string sess = "장 사이 (대기)";
   if(inE && inA) { act = 1; sess = "아시아·유럽 겹침"; }
   else if(inE)   { act = 1; sess = "유럽장"; }
   else if(inA)   { act = 0; sess = "아시아장"; }
   else if(inU)   { act = 2; sess = "뉴욕장"; }
   else if(brk)   { sess = "휴장 (매매 안 함)"; }

   string win = "—"; bool inWin = false;
   if(act >= 0)
   {
      datetime wf = ss[act].startK + 7200, wt = ss[act].startK + 10800;
      inWin = kst >= wf && kst < wt;
      win = StringSubstr(TimeToString(wf, TIME_MINUTES), 11) + "~" + StringSubstr(TimeToString(wt, TIME_MINUTES), 11);
   }

   LoadCalendar(kst, off);
   string block = BlockReason(kst, d);

   //--- 크기
   int colSig = 30, wName = 80;
   int xSig  = x0 + 8 + wName;
   int xCnt  = xSig + NSIG * colSig + 6;
   int xVer  = xCnt + 70;
   int xStop = xVer + 140;
   int xNote = xStop + 55;
   int W     = xNote + 330 - x0;
   int colS  = (W - 16 - wName) / 3;
   int H     = 8 + rh * 4 + (g_n + 1) * rh + 10 + (g_n + 1) * rh + rh + 10;
   Box("bg", x0, y0, W, H, C_BG);

   //--- 머리
   int y = y0 + 6;
   Lbl("t0", x0 + 8, y, "DDB 전광판 · 더캔이지추격깨 (1시간봉)", C_TXT, fs + 2, true);
   Lbl("t1", x0 + W - 260, y + 2, "KST " + TimeToString(kst, TIME_DATE | TIME_MINUTES) + (dst ? "  서머타임" : "  겨울"), C_DIM);
   y += rh + 2;
   Lbl("s0", x0 + 8, y, "현재: " + sess + "    매매 시간: " + win + (inWin ? "  ◀ 지금 매매 시간" : "  (지금 아님)"),
       inWin ? C_WAIT : C_TXT, fs, inWin);
   y += rh;
   if(block != "")
      Lbl("e0", x0 + 8, y, "오늘 매매 금지: " + block, C_BLOCK, fs, true);
   else
      Lbl("e0", x0 + 8, y, "오늘 피할 이벤트 없음" + (InpUseCalendar ? "" : " (캘린더 꺼짐)"), C_DIM);
   y += rh;
   Lbl("e1", x0 + 8, y, g_evNext != "" ? "다음 이벤트: " + g_evNext + " (KST)" : " ", C_DIM);
   y += rh;

   //--- 7가지 표 머리
   string hd[NSIG] = {"더", "캔", "이", "지", "추", "격", "깨"};
   Box("h1", x0 + 4, y - 2, W - 8, rh, C_HEAD);
   Lbl("hn", x0 + 8, y, "종목", C_TXT, fs, true);
   for(int k = 0; k < NSIG; k++) Lbl("hs" + (string)k, xSig + k * colSig + 8, y, hd[k], C_TXT, fs, true);
   Lbl("hc", xCnt, y, "매수:매도", C_TXT, fs, true);
   Lbl("hv", xVer, y, "판단", C_TXT, fs, true);
   Lbl("hp", xStop, y, "손절", C_TXT, fs, true);
   Lbl("hm", xNote, y, "메모", C_TXT, fs, true);
   y += rh;

   int kae[]; ArrayResize(kae, g_n);
   string cell[]; color ccol[]; ArrayResize(cell, g_n * 3); ArrayResize(ccol, g_n * 3);
   for(int i = 0; i < g_n; i++)
      for(int s = 0; s < 3; s++)
      {
         int kk; color cc;
         cell[i * 3 + s] = SessionCell(i, s, ss, shift, kst, off, kk, cc);
         ccol[i * 3 + s] = cc;
         if(s == act) kae[i] = kk;
      }

   for(int i = 0; i < g_n; i++)
   {
      if(act < 0) kae[i] = 0;
      int sig[NSIG]; string note; bool noTouch, squeeze, nearRes, nearSup;
      int rc = Compute(i, kae[i], sig, note, noTouch, squeeze, nearRes, nearSup);
      string id = (string)i;
      Lbl("n" + id, x0 + 8, y, g_name[i], C_TXT, fs, true);

      if(rc < 0)
      {
         for(int k = 0; k < NSIG; k++) Lbl("g" + id + "_" + (string)k, xSig + k * colSig + 8, y, "·", C_DIM);
         Lbl("c" + id, xCnt, y, "", C_DIM);
         Lbl("v" + id, xVer, y, "데이터 로딩", C_DIM);
         Lbl("p" + id, xStop, y, g_stop[i], C_DIM);
         Lbl("m" + id, xNote, y, "심볼명 확인: " + g_sym[i], C_DIM);
         y += rh;
         continue;
      }

      int buy = 0, sell = 0;
      for(int k = 0; k < NSIG; k++)
      {
         string t = sig[k] > 0 ? "매" : (sig[k] < 0 ? "도" : "–");
         color  c = sig[k] > 0 ? C_BUY : (sig[k] < 0 ? C_SELL : C_DIM);
         if(sig[k] > 0) buy++; else if(sig[k] < 0) sell++;
         Lbl("g" + id + "_" + (string)k, xSig + k * colSig + 8, y, t, c, fs, sig[k] != 0);
      }
      Lbl("c" + id, xCnt + 8, y, (string)buy + " : " + (string)sell, C_TXT);

      string v; color vc;
      if(block != "")                     { v = "매매 금지";        vc = C_BLOCK; }
      else if(squeeze)                    { v = "관망 · 횡보 박스";     vc = C_DIM; }
      else if(noTouch)                    { v = "대기 · 더블비 없음";  vc = C_WAIT; }
      else if(buy >= 3 && buy > sell)
      {
         if(nearRes)                      { v = "관망 · LVP 저항";  vc = C_DIM; }
         else                             { v = "매수 우위";        vc = C_BUY; }
      }
      else if(sell >= 3 && sell > buy)
      {
         if(nearSup)                      { v = "관망 · LVP 지지";  vc = C_DIM; }
         else                             { v = "매도 우위";        vc = C_SELL; }
      }
      else                                { v = "관망";             vc = C_DIM; }
      Lbl("v" + id, xVer, y, v, vc, fs + 1, true);
      Lbl("p" + id, xStop, y, g_stop[i], C_TXT);
      Lbl("m" + id, xNote, y, note, C_DIM, fs - 1);

      if(v != g_last[i])
      {
         if((v == "매수 우위" || v == "매도 우위") && g_last[i] != "" && inWin)
         {
            string msg = "DDB " + g_name[i] + " " + v + " (" + sess + ")";
            if(InpAlert) Alert(msg);
            if(InpPush)  SendNotification(msg);
         }
         g_last[i] = v;
      }
      y += rh;
   }

   //--- 장별 상황 표 (보조 근거)
   y += 10;
   Box("h2", x0 + 4, y - 2, W - 8, rh, C_HEAD);
   Lbl("an", x0 + 8, y, "장별 상황", C_TXT, fs, true);
   for(int s = 0; s < 3; s++)
      Lbl("as" + (string)s, x0 + 8 + wName + s * colS, y,
          SN[s] + "장 " + StringSubstr(TimeToString(ss[s].startK, TIME_MINUTES), 11) + (s == act ? " ◀" : ""),
          s == act ? C_WAIT : C_TXT, fs, true);
   y += rh;
   for(int i = 0; i < g_n; i++)
   {
      string id = (string)i;
      Lbl("an" + id, x0 + 8, y, g_name[i], C_TXT, fs, true);
      for(int s = 0; s < 3; s++)
         Lbl("ac" + id + "_" + (string)s, x0 + 8 + wName + s * colS, y, cell[i * 3 + s], ccol[i * 3 + s]);
      y += rh;
   }
   Lbl("lg", x0 + 8, y + 2,
       "▲▼ 장 시가 대비 · 고갱/저갱 = 앞 장 고가·저가 갱신 · 깨↑↓ = 첫 1시간 캔들 돌파 · ● 진행 중 · 더블비 = 20/2·4/4 볼린저 종가 돌파 · 7개 중 3개↑ = 우위 · 스탑로스 필수",
       C_DIM, fs - 1);
   ChartRedraw();
}

//+------------------------------------------------------------------+
int OnInit()
{
   g_n = SplitList(InpSymbols, g_sym);
   string nm[]; int nn = SplitList(InpNames, nm);
   string st[]; int ns = SplitList(InpStopPoints, st);
   ArrayResize(g_name, g_n); ArrayResize(g_stop, g_n); ArrayResize(g_last, g_n);
   ArrayResize(g_hBB, g_n); ArrayResize(g_hBB4, g_n);  ArrayResize(g_hMAf, g_n); ArrayResize(g_hMAs, g_n);
   ArrayResize(g_hATR, g_n); ArrayResize(g_hRSI, g_n);
   for(int i = 0; i < g_n; i++)
   {
      g_name[i] = (i < nn && nm[i] != "") ? nm[i] : g_sym[i];
      g_stop[i] = (i < ns) ? st[i] : "";
      g_last[i] = "";
      if(!SymbolSelect(g_sym[i], true))
         Print("DDB: 심볼을 찾을 수 없음 → ", g_sym[i], " (브로커 심볼명으로 바꿔 주세요)");
      g_hBB[i]  = iBands(g_sym[i], TF, InpBBPeriod, 0, InpBBDev, PRICE_CLOSE);
      g_hBB4[i] = iBands(g_sym[i], TF, InpOneBBPeriod, 0, InpOneBBDev, PRICE_CLOSE);
      g_hMAf[i] = iMA(g_sym[i], TF, InpMAFast, 0, MODE_SMA, PRICE_CLOSE);
      g_hMAs[i] = iMA(g_sym[i], TF, InpMASlow, 0, MODE_SMA, PRICE_CLOSE);
      g_hATR[i] = iATR(g_sym[i], TF, InpATRPeriod);
      g_hRSI[i] = iRSI(g_sym[i], TF, InpRSIPeriod, PRICE_CLOSE);
   }
   EventSetTimer(10);
   Update();
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   ObjectsDeleteAll(0, PFX);
   for(int i = 0; i < g_n; i++)
   {
      if(g_hBB[i]  != INVALID_HANDLE) IndicatorRelease(g_hBB[i]);
      if(g_hBB4[i] != INVALID_HANDLE) IndicatorRelease(g_hBB4[i]);
      if(g_hMAf[i] != INVALID_HANDLE) IndicatorRelease(g_hMAf[i]);
      if(g_hMAs[i] != INVALID_HANDLE) IndicatorRelease(g_hMAs[i]);
      if(g_hATR[i] != INVALID_HANDLE) IndicatorRelease(g_hATR[i]);
      if(g_hRSI[i] != INVALID_HANDLE) IndicatorRelease(g_hRSI[i]);
   }
   ChartRedraw();
}

void OnTimer() { Update(); }

int OnCalculate(const int rates_total, const int prev_calculated, const int begin, const double &price[])
{
   return rates_total;
}
//+------------------------------------------------------------------+
