package kr.natio.mace;

import org.bukkit.Material;

/** 메뉴에서 바꾸는 설정. 값은 choices의 번호로 저장한다. */
enum Option {
    COUNT("더미 수", Material.ARMOR_STAND, 1, "1마리", "3마리", "5마리"),
    ARMOR("더미 갑옷", Material.NETHERITE_CHESTPLATE, 0, "없음", "다이아몬드", "네더라이트", "네더라이트 + 보호 IV"),
    MOVE("더미 움직임", Material.LEATHER_BOOTS, 0, "가만히", "느리게", "빠르게"),
    ENCHANT("철퇴 마법", Material.ENCHANTED_BOOK, 1, "없음", "밀도 V", "관통 IV"),
    BURST("돌풍", Material.BREEZE_ROD, 1, "없음", "I", "II", "III"),
    HEIGHT("도약 높이", Material.FEATHER, 1, "10칸", "20칸", "30칸", "50칸"),
    ELYTRA("겉날개", Material.ELYTRA, 0, "끄기", "켜기");

    static final int[] COUNTS = {1, 3, 5};
    static final int[] HEIGHTS = {10, 20, 30, 50};

    final String label;
    final Material icon;
    final int def;
    final String[] choices;

    Option(String label, Material icon, int def, String... choices) {
        this.label = label;
        this.icon = icon;
        this.def = def;
        this.choices = choices;
    }

    static int[] defaults() {
        int[] v = new int[values().length];
        for (Option o : values()) v[o.ordinal()] = o.def;
        return v;
    }

    /** 도전 모드는 기록이 공평하도록 모두 같은 설정으로 한다. */
    static int[] challenge() {
        int[] v = defaults();
        v[BURST.ordinal()] = 2;
        return v;
    }
}
