package com.fitcommit.app.views;

import android.Manifest;
import android.app.Activity;
import android.app.AlertDialog;
import android.content.ActivityNotFoundException;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import android.graphics.BitmapFactory;
import android.location.LocationManager;
import android.net.Uri;
import android.os.CancellationSignal;
import android.util.AttributeSet;
import android.view.LayoutInflater;
import android.view.View;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;

import androidx.core.content.ContextCompat;
import androidx.core.location.LocationManagerCompat;

import com.fitcommit.app.R;
import com.fitcommit.app.services.ApiClient;
import com.fitcommit.app.services.TokenManager;

import org.json.JSONObject;

import java.io.IOException;
import java.util.concurrent.TimeUnit;

import okhttp3.Call;
import okhttp3.Callback;
import okhttp3.MediaType;
import okhttp3.OkHttpClient;
import okhttp3.Request;
import okhttp3.RequestBody;
import okhttp3.Response;

public final class HomeWeatherPanel extends LinearLayout {
    public static final int LOCATION_REQUEST = 4201;
    private static final String CITY_KEY = "city";
    private static final OkHttpClient HTTP = new OkHttpClient.Builder()
            .callTimeout(12, TimeUnit.SECONDS).followRedirects(false).build();
    private static final MediaType JSON = MediaType.get("application/json");
    private static final Place[] CITIES = {
        new Place("seoul", R.string.weather_city_seoul, 37.57, 126.98),
        new Place("busan", R.string.weather_city_busan, 35.18, 129.08),
        new Place("incheon", R.string.weather_city_incheon, 37.46, 126.71),
        new Place("daegu", R.string.weather_city_daegu, 35.87, 128.6),
        new Place("daejeon", R.string.weather_city_daejeon, 36.35, 127.38),
        new Place("gwangju", R.string.weather_city_gwangju, 35.16, 126.85),
        new Place("ulsan", R.string.weather_city_ulsan, 35.54, 129.31),
        new Place("sejong", R.string.weather_city_sejong, 36.48, 127.29),
        new Place("jeju", R.string.weather_city_jeju, 33.5, 126.53)
    };

    private final SharedPreferences settings;
    private final TextView title, temperature, details, status, tip;
    private final View tipCard, retry, attribution, attributionText, useLocation;
    private final ImageView logo;
    private Place place;
    private Uri sources;
    private Call weatherCall, logoCall;
    private CancellationSignal locationSignal;
    private boolean waitingForLocation, permissionRequested;

    public HomeWeatherPanel(Context context, AttributeSet attrs) {
        super(context, attrs);
        setOrientation(VERTICAL);
        LayoutInflater.from(context).inflate(R.layout.home_weather_panel, this, true);
        settings = context.getSharedPreferences("fitcommit_home_weather", Context.MODE_PRIVATE);
        title = findViewById(R.id.weatherPlace);
        temperature = findViewById(R.id.weatherTemperature);
        details = findViewById(R.id.weatherDetails);
        status = findViewById(R.id.weatherStatus);
        retry = findViewById(R.id.weatherRetry);
        attribution = findViewById(R.id.weatherAttribution);
        attributionText = findViewById(R.id.weatherAttributionText);
        logo = findViewById(R.id.weatherLogo);
        tipCard = findViewById(R.id.weatherTipCard);
        tip = findViewById(R.id.weatherTip);
        useLocation = findViewById(R.id.weatherUseLocation);
        useLocation.setOnClickListener(v -> requestLocation());
        findViewById(R.id.weatherChooseCity).setOnClickListener(v -> chooseCity());
        retry.setOnClickListener(v -> loadWeather());
        attribution.setOnClickListener(v -> openSources());
    }

    @Override protected void onAttachedToWindow() {
        super.onAttachedToWindow();
        String savedCity = settings.getString(CITY_KEY, "");
        for (Place city : CITIES) {
            if (city.id.equals(savedCity)) {
                place = city;
                loadWeather();
                break;
            }
        }
    }

    @Override protected void onDetachedFromWindow() {
        cancelLocation();
        cancelWeather();
        super.onDetachedFromWindow();
    }

    private void chooseCity() {
        String[] names = new String[CITIES.length];
        for (int i = 0; i < CITIES.length; i++) names[i] = getContext().getString(CITIES[i].name);
        new AlertDialog.Builder(getContext()).setTitle(R.string.weather_choose_city).setItems(names, (dialog, index) -> {
            cancelLocation();
            place = CITIES[index];
            settings.edit().putString(CITY_KEY, place.id).apply();
            loadWeather();
        }).show();
    }

    private void requestLocation() {
        if (getContext().checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED) {
            locate();
        } else if (getContext() instanceof Activity) {
            permissionRequested = true;
            ((Activity) getContext()).requestPermissions(
                    new String[]{ Manifest.permission.ACCESS_COARSE_LOCATION }, LOCATION_REQUEST);
        }
    }

    public void onLocationPermissionResult(boolean granted) {
        if (!permissionRequested) return;
        permissionRequested = false;
        if (granted) locate(); else showStatus(R.string.weather_location_failed);
    }

    private void locate() {
        LocationManager manager = getContext().getSystemService(LocationManager.class);
        if (manager == null) { showStatus(R.string.weather_location_failed); return; }
        cancelLocation();
        cancelWeather();
        waitingForLocation = true;
        useLocation.setEnabled(false);
        showStatus(R.string.weather_locating);
        final CancellationSignal signal = new CancellationSignal();
        locationSignal = signal;
        try {
            String provider = manager.isProviderEnabled(LocationManager.NETWORK_PROVIDER)
                    ? LocationManager.NETWORK_PROVIDER : LocationManager.GPS_PROVIDER;
            LocationManagerCompat.getCurrentLocation(manager, provider, signal,
                    ContextCompat.getMainExecutor(getContext()), location -> {
                        if (locationSignal != signal || !waitingForLocation) return;
                        cancelLocation();
                        if (location == null) showStatus(R.string.weather_location_failed);
                        else {
                            place = new Place("nearby", R.string.weather_nearby, location.getLatitude(), location.getLongitude());
                            loadWeather();
                        }
                    });
            postDelayed(() -> {
                if (locationSignal == signal) {
                    cancelLocation();
                    showStatus(R.string.weather_location_failed);
                }
            }, 10000);
        } catch (RuntimeException error) {
            cancelLocation();
            showStatus(R.string.weather_location_failed);
        }
    }

    private void cancelLocation() {
        CancellationSignal active = locationSignal;
        locationSignal = null;
        waitingForLocation = false;
        permissionRequested = false;
        if (active != null) active.cancel();
        useLocation.setEnabled(true);
    }

    private void cancelWeather() {
        if (weatherCall != null) weatherCall.cancel();
        if (logoCall != null) logoCall.cancel();
        weatherCall = null;
        logoCall = null;
    }

    private void showStatus(int message) {
        status.setText(message);
        status.setVisibility(VISIBLE);
    }

    private void loadWeather() {
        cancelWeather();
        if (place == null) return;
        title.setText(place.name);
        temperature.setVisibility(GONE);
        details.setVisibility(GONE);
        tipCard.setVisibility(GONE);
        attribution.setVisibility(GONE);
        retry.setVisibility(GONE);
        showStatus(R.string.weather_loading);
        String token = new TokenManager(getContext()).getAccessToken();
        try {
            if (token == null || !ApiClient.isConfigured()) throw new IllegalStateException();
            JSONObject requestBody = new JSONObject()
                    .put("latitude", Math.round(place.lat * 100) / 100.0)
                    .put("longitude", Math.round(place.lon * 100) / 100.0);
            Request request = new Request.Builder().url(ApiClient.FUNCTIONS_URL + "/home-weather")
                    .header("Authorization", "Bearer " + token)
                    .header("apikey", ApiClient.SUPABASE_ANON_KEY)
                    .post(RequestBody.create(JSON, requestBody.toString())).build();
            weatherCall = HTTP.newCall(request);
            weatherCall.enqueue(new Callback() {
                @Override public void onFailure(Call call, IOException error) {
                    post(() -> { if (weatherCall == call) showFailure(); });
                }
                @Override public void onResponse(Call call, Response response) {
                    try (Response closed = response) {
                        if (!closed.isSuccessful() || closed.body() == null) throw new IOException();
                        JSONObject value = new JSONObject(closed.body().string());
                        int degrees = value.getInt("temperature");
                        int feels = value.getInt("feelsLike");
                        Integer rain = value.isNull("rainChance") ? null : value.getInt("rainChance");
                        int condition = conditionLabel(value.optString("condition"));
                        int advice = tipLabel(value.optString("tip"));
                        Uri link = appleUrl(value.optString("attributionUrl"));
                        Uri mark = appleUrl(value.optString("logoUrl"));
                        post(() -> {
                            if (weatherCall == call) showWeather(degrees, feels, rain, condition, advice, link, mark);
                        });
                    } catch (Exception error) {
                        post(() -> { if (weatherCall == call) showFailure(); });
                    }
                }
            });
        } catch (Exception error) {
            showFailure();
        }
    }

    private void showFailure() {
        showStatus(R.string.weather_failed);
        retry.setVisibility(VISIBLE);
    }

    private void showWeather(int degrees, int feels, Integer rain, int condition, int advice, Uri link, Uri mark) {
        status.setVisibility(GONE);
        temperature.setText(getContext().getString(R.string.weather_temp, degrees, getContext().getString(condition)));
        temperature.setVisibility(VISIBLE);
        String text = getContext().getString(R.string.weather_feels, feels);
        if (rain != null) text += "\n" + getContext().getString(R.string.weather_rain_chance, rain);
        details.setText(text);
        details.setVisibility(VISIBLE);
        tip.setText(advice);
        tipCard.setVisibility(VISIBLE);
        sources = link;
        attribution.setVisibility(link == null ? GONE : VISIBLE);
        attributionText.setVisibility(VISIBLE);
        logo.setVisibility(GONE);
        if (mark == null) return;
        logoCall = HTTP.newCall(new Request.Builder().url(mark.toString()).build());
        logoCall.enqueue(new Callback() {
            @Override public void onFailure(Call call, IOException error) {}
            @Override public void onResponse(Call call, Response response) {
                try (Response closed = response) {
                    if (!closed.isSuccessful() || closed.body() == null) return;
                    android.graphics.Bitmap bitmap = BitmapFactory.decodeStream(closed.body().byteStream());
                    if (bitmap != null) post(() -> {
                        if (logoCall == call) {
                            logo.setImageBitmap(bitmap);
                            logo.setVisibility(VISIBLE);
                            attributionText.setVisibility(GONE);
                        }
                    });
                }
            }
        });
    }

    private void openSources() {
        if (sources == null) return;
        try { getContext().startActivity(new Intent(Intent.ACTION_VIEW, sources)); }
        catch (ActivityNotFoundException ignored) {}
    }

    private static Uri appleUrl(String value) {
        Uri url = Uri.parse(value);
        return "https".equals(url.getScheme()) && "weatherkit.apple.com".equals(url.getHost()) ? url : null;
    }

    private static int conditionLabel(String condition) {
        switch (condition) {
            case "Clear": case "MostlyClear": return R.string.weather_clear;
            case "PartlyCloudy": return R.string.weather_partly_cloudy;
            case "MostlyCloudy": case "Cloudy": return R.string.weather_cloudy;
            case "Foggy": case "Haze": return R.string.weather_fog;
            case "Drizzle": case "Rain": case "HeavyRain": case "SunShowers": return R.string.weather_rain;
            case "Thunderstorms": case "ScatteredThunderstorms": case "IsolatedThunderstorms": return R.string.weather_thunder;
            case "Flurries": case "Snow": case "HeavySnow": case "Blizzard": case "Sleet": case "WintryMix": return R.string.weather_snow;
            default: return R.string.weather_current;
        }
    }

    private static int tipLabel(String advice) {
        switch (advice) {
            case "rain": return R.string.weather_tip_rain;
            case "cold": return R.string.weather_tip_cold;
            case "cool": return R.string.weather_tip_cool;
            case "hot": return R.string.weather_tip_hot;
            default: return R.string.weather_tip_mild;
        }
    }

    private static final class Place {
        final String id;
        final int name;
        final double lat, lon;

        Place(String id, int name, double lat, double lon) {
            this.id = id;
            this.name = name;
            this.lat = lat;
            this.lon = lon;
        }
    }
}
