package kr.natio.mace;

import net.kyori.adventure.text.Component;
import net.kyori.adventure.text.format.NamedTextColor;
import net.kyori.adventure.text.format.TextDecoration;
import org.bukkit.Material;
import org.bukkit.NamespacedKey;
import org.bukkit.enchantments.Enchantment;
import org.bukkit.entity.Player;
import org.bukkit.inventory.ItemStack;
import org.bukkit.inventory.PlayerInventory;
import org.bukkit.persistence.PersistentDataType;

/** 연습용 아이템. */
final class Kit {
    static final String LAUNCH = "launch", CHALLENGE = "challenge", MENU = "menu";
    private static final String REFILL = "refill";

    private final NamespacedKey key;

    Kit(MacePractice plugin) {
        this.key = new NamespacedKey(plugin, "tool");
    }

    void give(Player p, int[] opt, boolean challenge) {
        PlayerInventory inv = p.getInventory();
        inv.clear();
        inv.setItem(0, mace(opt[Option.ENCHANT.ordinal()], opt[Option.BURST.ordinal()]));
        inv.setItem(1, refill(Material.WIND_CHARGE));
        inv.setItem(2, refill(Material.ENDER_PEARL));
        inv.setItem(3, tool(Material.FEATHER, LAUNCH,
                "도약 (" + Option.HEIGHT.choices[opt[Option.HEIGHT.ordinal()]] + ") — 우클릭"));
        if (opt[Option.ELYTRA.ordinal()] == 1) {
            ItemStack elytra = new ItemStack(Material.ELYTRA);
            elytra.editMeta(m -> m.setUnbreakable(true));
            inv.setChestplate(elytra);
            inv.setItem(4, refill(Material.FIREWORK_ROCKET));
        }
        inv.setItem(7, tool(Material.CLOCK, CHALLENGE, challenge ? "도전 그만두기 — 우클릭" : "도전 시작 — 우클릭"));
        if (!challenge) inv.setItem(8, tool(Material.NETHER_STAR, MENU, "설정 — 우클릭"));
    }

    private static ItemStack mace(int enchant, int burst) {
        ItemStack it = new ItemStack(Material.MACE);
        it.editMeta(m -> {
            m.setUnbreakable(true);
            if (enchant == 1) m.addEnchant(Enchantment.DENSITY, 5, true);
            if (enchant == 2) m.addEnchant(Enchantment.BREACH, 4, true);
            if (burst > 0) m.addEnchant(Enchantment.WIND_BURST, burst, true);
        });
        return it;
    }

    private ItemStack tool(Material m, String id, String name) {
        ItemStack it = new ItemStack(m);
        it.editMeta(meta -> {
            meta.displayName(Component.text(name, NamedTextColor.GOLD).decoration(TextDecoration.ITALIC, false));
            meta.getPersistentDataContainer().set(key, PersistentDataType.STRING, id);
        });
        return it;
    }

    private ItemStack refill(Material m) {
        ItemStack it = new ItemStack(m, m.getMaxStackSize());
        it.editMeta(meta -> meta.getPersistentDataContainer().set(key, PersistentDataType.STRING, REFILL));
        return it;
    }

    String id(ItemStack it) {
        if (it == null || !it.hasItemMeta()) return null;
        return it.getItemMeta().getPersistentDataContainer().get(key, PersistentDataType.STRING);
    }

    /** 던진 만큼 다시 채운다. */
    void refill(Player p) {
        for (ItemStack it : p.getInventory().getContents()) {
            if (it != null && it.getAmount() < it.getMaxStackSize() && REFILL.equals(id(it))) {
                it.setAmount(it.getMaxStackSize());
            }
        }
    }
}
