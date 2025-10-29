//+------------------------------------------------------------------+
//|  EA_Ichimoku_Ventas_Trailing_Kijun.mq4                          |
//|  Solo VENTAS - rebote en Tenkan, filtro nube, SL en nube,        |
//|  TP $8, trailing en Kijun después de 8 velas                     |
//+------------------------------------------------------------------+
#property strict

input double Lots = 0.01;
input double TP_USD = 8.0;
input double CloudSL_ExtraPips = 2;
input double Tenkan_TolerancePips = 2;
input int MaxTrades = 2;
input int MagicNumber = 777002;

datetime ultimaVelaOperada = 0;

//--- Estructura para registrar apertura de cada trade
struct TradeData
{
   int ticket;
   datetime openTime;
};
TradeData trades[100];
int tradeCount = 0;

//--------------------------------------------------------------------
// Funciones auxiliares
//--------------------------------------------------------------------
double PipSize()
{
   int d = MarketInfo(Symbol(), MODE_DIGITS);
   double p = MarketInfo(Symbol(), MODE_POINT);
   if(d==3 || d==5) return(p*10.0);
   return(p);
}

double ValuePerPointForLot()
{
   double v = MarketInfo(Symbol(), MODE_TICKVALUE);
   if(v <= 0) v = 0.0001;
   return(v);
}

int CountEAOpenOrders()
{
   int cnt = 0;
   for(int i=0;i<OrdersTotal();i++)
      if(OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         if(OrderMagicNumber()==MagicNumber && OrderSymbol()==Symbol())
            cnt++;
   return cnt;
}

datetime GetOpenTime(int ticket)
{
   for(int i=0;i<tradeCount;i++)
      if(trades[i].ticket == ticket)
         return trades[i].openTime;
   return 0;
}

//--------------------------------------------------------------------
// Función principal
//--------------------------------------------------------------------
void OnTick()
{
   if(CountEAOpenOrders() >= MaxTrades) return;

   datetime tiempoVela = iTime(NULL,0,0);
   if(tiempoVela == ultimaVelaOperada) return;

   //--- Ichimoku
   double tenkan0  = iIchimoku(NULL,0,9,26,52,MODE_TENKANSEN,0);
   double kijun0   = iIchimoku(NULL,0,9,26,52,MODE_KIJUNSEN,0);
   double senkouA  = iIchimoku(NULL,0,9,26,52,MODE_SENKOUSPANA,26);
   double senkouB  = iIchimoku(NULL,0,9,26,52,MODE_SENKOUSPANB,26);

   double cloudTop   = MathMax(senkouA, senkouB);
   double cloudBottom= MathMin(senkouA, senkouB);

   bool debajoNube = (Bid < cloudBottom);
   bool tendenciaBajista = (tenkan0 < kijun0);

   double pip = PipSize();
   double tolerancia = Tenkan_TolerancePips * pip;
   double tenkan_prev = iIchimoku(NULL,0,9,26,52,MODE_TENKANSEN,1);
   double close_prev  = iClose(NULL,0,1);
   bool cercaTenkan = (MathAbs(Ask - tenkan0) <= tolerancia);
   bool reboteDesdeArriba = (close_prev > tenkan_prev && Ask <= tenkan0 + tolerancia);

   if(debajoNube && tendenciaBajista && cercaTenkan && reboteDesdeArriba)
   {
      double tickValue = ValuePerPointForLot();
      double valuePerPoint = tickValue * Lots;
      double pointsTP = TP_USD / valuePerPoint;
      double point = MarketInfo(Symbol(), MODE_POINT);

      double tp_price = Bid - pointsTP * point;
      double sl_price = cloudTop + CloudSL_ExtraPips * pip;

      int slippage = 3;
      int ticket = OrderSend(Symbol(), OP_SELL, Lots, Bid, slippage, sl_price, tp_price,
                             "Sell Ichimoku", MagicNumber, 0, clrRed);

      if(ticket > 0)
      {
         Print("✅ Venta abierta: ", ticket, " SL=", DoubleToString(sl_price,Digits),
               " TP=", DoubleToString(tp_price,Digits));
         ultimaVelaOperada = tiempoVela;
         trades[tradeCount].ticket = ticket;
         trades[tradeCount].openTime = TimeCurrent();
         tradeCount++;
      }
      else
      {
         Print("❌ Error al abrir venta: ", GetLastError());
      }
   }

   //--- Trailing en Kijun después de 8 velas
   for(int i=0;i<OrdersTotal();i++)
   {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES)) continue;
      if(OrderSymbol()!=Symbol() || OrderMagicNumber()!=MagicNumber) continue;
      if(OrderType()!=OP_SELL) continue;

      datetime openTime = GetOpenTime(OrderTicket());
      if(openTime == 0) continue;

      // Calcular cuántas velas han pasado desde la apertura
      int candlesPassed = iBarShift(NULL,0,openTime,true);
      if(candlesPassed < 8) continue; // esperar 8 velas

      // Obtener Kijun actual
      double kijun = iIchimoku(NULL,0,9,26,52,MODE_KIJUNSEN,0);

      double newSL = kijun;
      if(newSL <= Ask) newSL = Ask + pip; // asegurar que el SL esté por encima del precio actual

      double currentSL = OrderStopLoss();
      if(currentSL==0 || newSL < currentSL - pip)
      {
         bool ok = OrderModify(OrderTicket(), OrderOpenPrice(), newSL, OrderTakeProfit(), 0, clrBlue);
         if(ok)
            Print("🔄 Trailing en Kijun: Ticket=",OrderTicket()," SL=",DoubleToString(newSL,Digits),
                  " (",candlesPassed," velas)");
         else
            Print("⚠️ Error al trailing Kijun: ",GetLastError());
      }
   }
}
