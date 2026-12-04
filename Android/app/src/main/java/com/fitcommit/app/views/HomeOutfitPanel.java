package com.fitcommit.app.views;

import android.animation.AnimatorSet;
import android.animation.ObjectAnimator;
import android.animation.PropertyValuesHolder;
import android.animation.ValueAnimator;
import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.Rect;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.util.AttributeSet;
import android.view.LayoutInflater;
import android.view.View;
import android.view.ViewTreeObserver;
import android.view.animation.DecelerateInterpolator;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;

import com.fitcommit.app.R;
import com.fitcommit.app.models.ClosetItem;
import com.fitcommit.app.services.BackgroundRemover;
import com.fitcommit.app.services.ClothesBackendService;
import com.fitcommit.app.services.ClothingStorage;
import com.fitcommit.app.services.TokenManager;
import com.fitcommit.app.utils.UiUtils;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.io.File;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Calendar;
import java.util.Collections;
import java.util.Comparator;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Objects;
import java.util.Set;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;

public final class HomeOutfitPanel extends LinearLayout {
    private final TextView title, description, action, reuse, closet;
    private final LinearLayout tiles;
    private final View artwork, selectionPanel;
    private final View[] artworkIcons;
    private final Rect artworkBounds = new Rect();
    private final ViewTreeObserver.OnScrollChangedListener artworkObserver = this::playArtworkWhenVisible;
    private final ViewTreeObserver.OnGlobalLayoutListener artworkLayoutObserver = this::playArtworkWhenVisible;
    private final ClothesBackendService service;
    private final TokenManager tokens;
    private final Handler main = new Handler(Looper.getMainLooper());
    private ExecutorService worker;
    private Future<?> inventoryRequest, photoRequest;
    private List<ClosetItem> localItems = Collections.emptyList();
    private List<ClosetItem> remoteItems;
    private List<ClosetItem> renderedItems = Collections.emptyList();
    private String accountId;
    private WornOutfit saved;
    private Integer feelsLike;
    private int advice = R.string.weather_tip_pending;
    private int inventoryGeneration, photoGeneration;
    private boolean loading, showingPrevious;
    private boolean artworkHasPlayed;
    private AnimatorSet artworkMotion;
    private Runnable openCloset = () -> {};
    private Runnable addClothing = () -> {};

    public HomeOutfitPanel(Context context, AttributeSet attrs) {
        super(context, attrs);
        setOrientation(VERTICAL);
        LayoutInflater.from(context).inflate(R.layout.home_outfit_panel, this, true);
        title = findViewById(R.id.outfitTitle);
        description = findViewById(R.id.outfitDescription);
        action = findViewById(R.id.outfitAction);
        reuse = findViewById(R.id.outfitReuse);
        closet = findViewById(R.id.outfitCloset);
        tiles = findViewById(R.id.outfitPieces);
        selectionPanel = findViewById(R.id.outfitSelection);
        artwork = findViewById(R.id.outfitArtwork);
        artworkIcons = new View[]{findViewById(R.id.outfitJacketArt), findViewById(R.id.outfitCapArt),
                findViewById(R.id.outfitSneakerArt)};
        setArtworkColors(R.id.outfitJacketTile, 0xFF3255C3, 0xFF192D76);
        setArtworkColors(R.id.outfitCapTile, 0xFFE0E3FF, 0xFFC0CAFF);
        setArtworkColors(R.id.outfitSneakerTile, 0xFFA8BDFA, 0xFF7091EB);
        service = new ClothesBackendService(context);
        tokens = new TokenManager(context);
        reuse.setOnClickListener(v -> {
            showingPrevious = !showingPrevious;
            render();
        });
    }

    public void setActions(Runnable openCloset, Runnable addClothing) {
        this.openCloset = openCloset;
        this.addClothing = addClothing;
    }

    @Override protected void onAttachedToWindow() {
        super.onAttachedToWindow();
        worker = Executors.newFixedThreadPool(2);
        refreshInventory();
        if (!artworkHasPlayed) {
            getViewTreeObserver().addOnScrollChangedListener(artworkObserver);
            getViewTreeObserver().addOnGlobalLayoutListener(artworkLayoutObserver);
        }
    }

    @Override protected void onDetachedFromWindow() {
        inventoryGeneration++;
        photoGeneration++;
        stopObservingArtwork();
        if (artworkMotion != null) {
            artworkMotion.end();
            artworkMotion = null;
        }
        worker.shutdownNow();
        worker = null;
        renderedItems = Collections.emptyList();
        tiles.removeAllViews();
        tiles.setVisibility(GONE);
        super.onDetachedFromWindow();
    }

    private void setArtworkColors(int tile, int start, int end) {
        findViewById(tile).setBackground(new GradientDrawable(
                GradientDrawable.Orientation.TL_BR, new int[]{start, end}));
    }

    private void playArtworkWhenVisible() {
        if (artworkHasPlayed || !isAttachedToWindow() || artwork.getHeight() == 0
                || !artwork.getGlobalVisibleRect(artworkBounds)
                || artworkBounds.height() < artwork.getHeight() * 0.45f) return;
        artworkHasPlayed = true;
        stopObservingArtwork();
        if (Build.VERSION.SDK_INT >= 26 && !ValueAnimator.areAnimatorsEnabled()) return;
        ObjectAnimator[] motions = new ObjectAnimator[artworkIcons.length];
        int travel = UiUtils.dp(getContext(), 14);
        for (int index = 0; index < artworkIcons.length; index++) {
            View icon = artworkIcons[index];
            float tilt = icon.getRotation();
            ObjectAnimator motion = ObjectAnimator.ofPropertyValuesHolder(icon,
                    PropertyValuesHolder.ofFloat(View.TRANSLATION_Y, 0, travel * 0.5f, -travel, 0),
                    PropertyValuesHolder.ofFloat(View.ROTATION, tilt, tilt * 0.4f, tilt * 2, tilt),
                    PropertyValuesHolder.ofFloat(View.SCALE_X, 1, 0.95f, 1.10f, 1),
                    PropertyValuesHolder.ofFloat(View.SCALE_Y, 1, 0.95f, 1.10f, 1));
            motion.setDuration(1280);
            motion.setStartDelay(index * 150L);
            motion.setInterpolator(new DecelerateInterpolator());
            motions[index] = motion;
        }
        artworkMotion = new AnimatorSet();
        artworkMotion.playTogether(motions);
        artworkMotion.start();
    }

    private void stopObservingArtwork() {
        ViewTreeObserver observer = getViewTreeObserver();
        observer.removeOnScrollChangedListener(artworkObserver);
        observer.removeOnGlobalLayoutListener(artworkLayoutObserver);
    }

    public void refreshInventory() {
        if (worker == null) return;
        String user = tokens.getUserId();
        if (!Objects.equals(accountId, user)) {
            accountId = user;
            remoteItems = null;
            showingPrevious = false;
            saved = user == null ? null : WornOutfit.decode(ClothingStorage.loadWornOutfit(getContext(), user));
        }
        localItems = ClothingStorage.load(getContext());
        loading = user != null && service.isConfigured();
        render();
        if (inventoryRequest != null) inventoryRequest.cancel(true);
        int generation = ++inventoryGeneration;
        if (!loading) return;
        inventoryRequest = worker.submit(() -> {
            List<ClosetItem> result;
            try { result = service.fetchClothesMetadata(); }
            catch (Exception error) { result = null; }
            List<ClosetItem> fetched = result;
            main.post(() -> {
                if (generation != inventoryGeneration || !Objects.equals(user, tokens.getUserId())) return;
                if (fetched != null) remoteItems = fetched;
                loading = false;
                render();
            });
        });
    }

    public void setWeather(Integer feelsLike, int advice) {
        if (Objects.equals(this.feelsLike, feelsLike) && this.advice == advice) return;
        this.feelsLike = feelsLike;
        this.advice = advice;
        render();
    }

    private List<ClosetItem> inventory() {
        if (remoteItems == null) return localItems;
        Set<String> remoteIds = new HashSet<>();
        List<ClosetItem> items = new ArrayList<>();
        for (ClosetItem remote : remoteItems) {
            remoteIds.add(remote.remoteId);
            ClosetItem local = localItems.stream()
                    .filter(item -> remote.remoteId.equals(item.remoteId))
                    .findFirst().orElse(null);
            items.add(local != null && ("sync_failed".equals(local.syncStatus)
                    || (local.imagePath != null && new File(local.imagePath).isFile())) ? local : remote);
        }
        for (ClosetItem local : localItems) {
            if (local.remoteId.isEmpty() || (!remoteIds.contains(local.remoteId) && "sync_failed".equals(local.syncStatus))) {
                items.add(local);
            }
        }
        items.sort(Comparator.comparingLong((ClosetItem item) -> item.createdAt).reversed());
        return items;
    }

    private void render() {
        List<ClosetItem> items = inventory();
        List<ClosetItem> previous = saved == null ? Collections.emptyList() : saved.resolve(items);
        boolean wornToday = !previous.isEmpty() && sameDay(saved.date, System.currentTimeMillis());
        boolean canReuse = !wornToday && !previous.isEmpty() && saved.fits(feelsLike);
        boolean useSaved = wornToday || (showingPrevious && canReuse);
        List<ClosetItem> selected = useSaved ? previous : recommend(items, feelsLike, advice == R.string.weather_tip_rain);
        boolean unavailable = remoteItems == null && accountId != null;
        boolean empty = selected.isEmpty() && !loading && !unavailable;

        title.setText(wornToday ? R.string.home_outfit_today : R.string.home_outfit_title);
        reuse.setVisibility(canReuse ? VISIBLE : GONE);
        reuse.setText(showingPrevious ? R.string.home_outfit_recommend : R.string.home_outfit_reuse);
        closet.setText(empty ? R.string.home_outfit_add : R.string.weather_open_closet);
        closet.setOnClickListener(v -> {
            if (empty) addClothing.run(); else openCloset.run();
        });
        selectionPanel.setVisibility(selected.isEmpty() ? GONE : VISIBLE);
        action.setVisibility(GONE);

        if (!selected.isEmpty()) {
            description.setText(useSaved
                    ? (wornToday ? R.string.home_outfit_saved : R.string.home_outfit_previous)
                    : (feelsLike == null ? R.string.home_outfit_recent : advice));
            if (!wornToday && accountId != null) {
                action.setText(R.string.home_outfit_wear);
                action.setVisibility(VISIBLE);
                action.setOnClickListener(v -> record(selected));
            }
        } else if (loading) {
            description.setText(R.string.home_outfit_loading);
        } else if (unavailable) {
            description.setText(R.string.home_outfit_failed);
        } else {
            description.setText(R.string.home_outfit_empty);
        }
        showTiles(selected);
    }

    private void record(List<ClosetItem> selected) {
        if (accountId == null || !accountId.equals(tokens.getUserId())) return;
        List<String> ids = new ArrayList<>();
        for (ClosetItem item : selected) ids.add(itemId(item));
        WornOutfit record = new WornOutfit(System.currentTimeMillis(), ids, feelsLike);
        try {
            ClothingStorage.saveWornOutfit(getContext(), accountId, record.encode());
            saved = record;
            showingPrevious = false;
            render();
        } catch (JSONException error) {
            description.setText(R.string.home_outfit_save_failed);
        }
    }

    private void showTiles(List<ClosetItem> selected) {
        if (selected.equals(renderedItems) && tiles.getChildCount() == selected.size()) return;
        if (photoRequest != null) photoRequest.cancel(true);
        int generation = ++photoGeneration;
        renderedItems = selected;
        tiles.removeAllViews();
        tiles.setVisibility(selected.isEmpty() ? GONE : VISIBLE);
        if (selected.isEmpty() || worker == null) return;

        Context context = getContext();
        boolean stacked = getResources().getConfiguration().fontScale >= 1.5f;
        tiles.setOrientation(stacked ? VERTICAL : HORIZONTAL);
        List<ImageView> photos = new ArrayList<>();
        for (ClosetItem item : selected) {
            LinearLayout tile = new LinearLayout(context);
            tile.setOrientation(VERTICAL);
            LayoutParams params = stacked ? new LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT)
                    : new LayoutParams(0, LayoutParams.WRAP_CONTENT, 1);
            if (!photos.isEmpty()) {
                if (stacked) params.topMargin = UiUtils.dp(context, 10);
                else params.setMarginStart(UiUtils.dp(context, 8));
            }
            tiles.addView(tile, params);

            ImageView photo = new ImageView(context);
            photo.setScaleType(ImageView.ScaleType.FIT_CENTER);
            photo.setImageResource(R.drawable.ic_garment);
            photo.setColorFilter(context.getColor(R.color.fit_text_secondary));
            photo.setBackgroundResource(R.drawable.bg_image_tile);
            photo.setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_NO);
            int inset = UiUtils.dp(context, 28);
            photo.setPadding(inset, inset, inset, inset);
            tile.addView(photo, new LayoutParams(LayoutParams.MATCH_PARENT, UiUtils.dp(context, 94)));
            photos.add(photo);

            TextView label = new TextView(context);
            label.setText(itemName(item));
            label.setTextSize(12);
            label.setTextColor(context.getColor(R.color.fit_text));
            label.setTypeface(Typeface.DEFAULT, Typeface.BOLD);
            if (!stacked) label.setMaxLines(2);
            LayoutParams labelParams = new LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT);
            labelParams.topMargin = UiUtils.dp(context, 7);
            tile.addView(label, labelParams);
        }

        String user = accountId;
        photoRequest = worker.submit(() -> {
            for (int index = 0; index < selected.size() && !Thread.currentThread().isInterrupted(); index++) {
                ClosetItem item = selected.get(index);
                Bitmap bitmap;
                try {
                    bitmap = BackgroundRemover.loadOrientedBitmap(service.resolveClosetImage(item), 360);
                } catch (Exception error) { continue; }
                if (bitmap == null) continue;
                ImageView photo = photos.get(index);
                main.post(() -> {
                    if (generation != photoGeneration || !Objects.equals(user, tokens.getUserId())) {
                        bitmap.recycle();
                        return;
                    }
                    int inset = UiUtils.dp(context, 6);
                    photo.clearColorFilter();
                    photo.setPadding(inset, inset, inset, inset);
                    photo.setImageBitmap(bitmap);
                });
            }
        });
    }

    private String itemName(ClosetItem item) {
        String name = item.name == null ? "" : item.name.trim();
        if (!name.isEmpty() && !name.equalsIgnoreCase(item.category)) return name;
        int labelIndex = role(item.category);
        return labelIndex < 0 ? getResources().getString(R.string.category_other)
                : getResources().getStringArray(R.array.clothing_category_labels)[labelIndex];
    }

    private static int role(String category) {
        String value = category == null ? "" : category.toLowerCase(Locale.ROOT);
        if (contains(value, "outer", "jacket", "coat", "아우터", "겉옷")) return 2;
        if (contains(value, "top", "shirt", "상의")) return 0;
        if (contains(value, "bottom", "pants", "skirt", "하의")) return 1;
        if (contains(value, "shoe", "신발")) return 3;
        if (contains(value, "dress", "원피스")) return 6;
        return -1;
    }

    static List<ClosetItem> recommend(List<ClosetItem> items, Integer feelsLike, boolean rain) {
        if (feelsLike == null) return items.subList(0, Math.min(3, items.size()));
        String[] seasons = feelsLike <= 5 ? new String[]{"winter", "겨울"}
                : feelsLike >= 27 ? new String[]{"summer", "여름"}
                : new String[]{"spring", "fall", "autumn", "봄", "가을"};
        ClosetItem top = match(items, 0, seasons);
        ClosetItem bottom = match(items, 1, seasons);
        ClosetItem dress = match(items, 6, seasons);
        List<ClosetItem> pieces = new ArrayList<>((top == null || bottom == null) && dress != null
                ? Collections.singletonList(dress) : Arrays.asList(top, bottom));
        pieces.removeIf(Objects::isNull);
        ClosetItem outer = match(items, 2, seasons);
        if ((feelsLike <= 17 || rain) && outer != null) pieces.add(outer);
        ClosetItem shoes = match(items, 3, seasons);
        if (pieces.size() < 3 && shoes != null) pieces.add(shoes);
        return pieces.isEmpty() ? items.subList(0, Math.min(3, items.size())) : pieces;
    }

    private static ClosetItem match(List<ClosetItem> items, int category, String[] seasons) {
        ClosetItem fallback = null;
        for (ClosetItem item : items) {
            if (role(item.category) != category) continue;
            if (fallback == null) fallback = item;
            String season = item.season == null ? "" : item.season.toLowerCase(Locale.ROOT);
            if (contains(season, "all", "사계절") || contains(season, seasons)) return item;
        }
        return fallback;
    }

    private static boolean contains(String text, String... options) {
        for (String option : options) if (text.contains(option)) return true;
        return false;
    }

    private static String itemId(ClosetItem item) {
        return item.remoteId.isEmpty() ? item.localId : item.remoteId;
    }

    private static boolean sameDay(long left, long right) {
        Calendar a = Calendar.getInstance();
        Calendar b = Calendar.getInstance();
        a.setTimeInMillis(left);
        b.setTimeInMillis(right);
        return a.get(Calendar.YEAR) == b.get(Calendar.YEAR) && a.get(Calendar.DAY_OF_YEAR) == b.get(Calendar.DAY_OF_YEAR);
    }

    private static final class WornOutfit {
        final long date;
        final List<String> ids;
        final Integer feelsLike;

        WornOutfit(long date, List<String> ids, Integer feelsLike) {
            this.date = date;
            this.ids = ids;
            this.feelsLike = feelsLike;
        }

        String encode() throws JSONException {
            return new JSONObject().put("date", date).put("ids", new JSONArray(ids)).put("feelsLike", feelsLike).toString();
        }

        static WornOutfit decode(String encoded) {
            if (encoded == null) return null;
            try {
                JSONObject value = new JSONObject(encoded);
                JSONArray array = value.getJSONArray("ids");
                List<String> ids = new ArrayList<>();
                for (int i = 0; i < array.length(); i++) ids.add(array.getString(i));
                return new WornOutfit(value.getLong("date"), ids,
                        value.isNull("feelsLike") ? null : value.getInt("feelsLike"));
            } catch (JSONException error) { return null; }
        }

        boolean fits(Integer temperature) {
            return feelsLike == null || temperature == null || Math.abs(feelsLike - temperature) <= 7;
        }

        List<ClosetItem> resolve(List<ClosetItem> items) {
            List<ClosetItem> matched = new ArrayList<>();
            for (String id : ids) {
                ClosetItem match = items.stream().filter(item -> itemId(item).equals(id) || item.localId.equals(id))
                        .findFirst().orElse(null);
                if (match == null) return Collections.emptyList();
                matched.add(match);
            }
            return matched;
        }
    }
}
