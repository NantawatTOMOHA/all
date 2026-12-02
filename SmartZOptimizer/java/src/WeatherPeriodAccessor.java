package smartzoptimizer.szo;

import java.lang.reflect.Field;
import java.lang.reflect.Method;

public class WeatherPeriodAccessor {

    public static Field  f_weatherNoise = null;
    public static Field  f_startTime    = null;
    public static Method m_getDuration  = null;  // getDuration()はpublicなのでMethodで取得
    public static boolean fieldsReady   = false;

    public static void ensureFields() {
        if (fieldsReady) return;
        try {
            Class<?> cls = Class.forName("zombie.iso.weather.WeatherPeriod");

            // startTimeはprivateフィールド
            for (Field f : cls.getDeclaredFields()) {
                f.setAccessible(true);
                String name = f.getName();
                if (name.equals("weatherNoise")) f_weatherNoise = f;
                if (name.equals("startTime"))    f_startTime    = f;
            }

            // durationはpublicメソッドgetDuration()で取得
            m_getDuration = cls.getMethod("getDuration");

            fieldsReady = (f_startTime != null && m_getDuration != null);

            System.out.println("[SmartZOptimizer] WeatherPeriod fields cached."
                + " startTime=" + (f_startTime != null)
                + " getDuration=" + (m_getDuration != null)
                + " weatherNoise=" + (f_weatherNoise != null));

            if (!fieldsReady)
                System.err.println("[SmartZOptimizer] WeatherPeriod: Missing fields!");

        } catch (Exception e) {
            System.err.println("[SmartZOptimizer] WeatherPeriod Error: " + e.getMessage());
        }
    }
}
