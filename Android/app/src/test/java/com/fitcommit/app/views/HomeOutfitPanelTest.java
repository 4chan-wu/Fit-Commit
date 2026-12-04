package com.fitcommit.app.views;

import static org.junit.Assert.assertEquals;

import com.fitcommit.app.models.ClosetItem;

import org.junit.Test;

import java.util.Arrays;
import java.util.Collections;

public class HomeOutfitPanelTest {
    private final ClosetItem summerTop = new ClosetItem("린넨 셔츠", "top", "", "여름");
    private final ClosetItem winterTop = new ClosetItem("니트", "상의", "", "winter");
    private final ClosetItem bottom = new ClosetItem("데님", "bottom", "", "사계절");
    private final ClosetItem outer = new ClosetItem("코트", "아우터", "", "겨울");
    private final ClosetItem shoes = new ClosetItem("스니커즈", "shoes", "", "all-season");
    private final ClosetItem dress = new ClosetItem("원피스", "dress", "", "봄");

    @Test
    public void coldDayChoosesOneSeasonalTopAndOuterwear() {
        assertEquals(Arrays.asList(winterTop, bottom, outer),
                HomeOutfitPanel.recommend(Arrays.asList(summerTop, winterTop, bottom, shoes, outer), 3, false));
    }

    @Test
    public void warmDayKeepsShoesInsteadOfAnExtraLayer() {
        assertEquals(Arrays.asList(summerTop, bottom, shoes),
                HomeOutfitPanel.recommend(Arrays.asList(winterTop, summerTop, bottom, outer, shoes), 28, false));
    }

    @Test
    public void dressReplacesIncompleteSeparatesAndWeatherFailureKeepsRecentItems() {
        assertEquals(Arrays.asList(dress, outer, shoes),
                HomeOutfitPanel.recommend(Arrays.asList(summerTop, dress, shoes, outer), 12, false));
        assertEquals(Arrays.asList(summerTop, dress, shoes),
                HomeOutfitPanel.recommend(Arrays.asList(summerTop, dress, shoes, outer), null, false));
        assertEquals(Collections.emptyList(), HomeOutfitPanel.recommend(Collections.emptyList(), 12, false));
    }
}
