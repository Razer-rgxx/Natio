package kr.natio.mace;

import net.kyori.adventure.text.Component;
import net.kyori.adventure.text.format.NamedTextColor;
import net.kyori.adventure.text.format.TextDecoration;
import org.bukkit.Bukkit;
import org.bukkit.Material;
import org.bukkit.entity.Player;
import org.bukkit.inventory.Inventory;
import org.bukkit.inventory.InventoryHolder;
import org.bukkit.inventory.ItemFlag;
import org.bukkit.inventory.ItemStack;

import java.util.ArrayList;
import java.util.List;

/** 설정 창. 좌클릭 다음, 우클릭 이전. */
final class Menu implements InventoryHolder {
    private static final int FIRST = 10, CHALLENGE = 21, LEAVE = 23;

    private final Session session;
    private final Inventory inv;

    Menu(Session session) {
        this.session = session;
        this.inv = Bukkit.createInventory(this, 27, Component.text("철퇴 연습장 설정"));
        draw();
    }

    private void draw() {
        for (Option o : Option.values()) {
            int cur = session.stats.options[o.ordinal()];
            List<Component> lore = new ArrayList<>();
            for (int i = 0; i < o.choices.length; i++) {
                lore.add(text((i == cur ? "▶ " : "   ") + o.choices[i], i == cur ? NamedTextColor.GREEN : NamedTextColor.GRAY));
            }
            lore.add(Component.empty());
            lore.add(text("좌클릭: 다음 / 우클릭: 이전", NamedTextColor.DARK_GRAY));
            inv.setItem(FIRST + o.ordinal(), icon(o.icon, o.label + ": " + o.choices[cur], lore));
        }
        inv.setItem(CHALLENGE, icon(Material.CLOCK, "도전 시작", List.of(
                text("제한 시간 안에 최대한 많이 내려찍기", NamedTextColor.GRAY),
                text("설정은 모두에게 똑같이 고정된다", NamedTextColor.GRAY))));
        inv.setItem(LEAVE, icon(Material.OAK_DOOR, "나가기", List.of()));
    }

    void click(Player p, int slot, boolean right) {
        if (slot == LEAVE) {
            p.closeInventory();
            session.plugin.leave(p);
        } else if (slot == CHALLENGE) {
            p.closeInventory();
            session.toggleChallenge();
        } else if (slot >= FIRST && slot < FIRST + Option.values().length && !session.inChallenge()) {
            Option o = Option.values()[slot - FIRST];
            int n = o.choices.length;
            int[] v = session.stats.options;
            v[o.ordinal()] = Math.floorMod(v[o.ordinal()] + (right ? -1 : 1), n);
            session.apply();
            draw();
            p.playSound(p.getLocation(), "minecraft:ui.button.click", 0.5f, 1.2f);
        }
    }

    private static Component text(String s, NamedTextColor c) {
        return Component.text(s, c).decoration(TextDecoration.ITALIC, false);
    }

    private static ItemStack icon(Material m, String name, List<Component> lore) {
        ItemStack it = new ItemStack(m);
        it.editMeta(meta -> {
            meta.displayName(text(name, NamedTextColor.GOLD));
            meta.lore(lore);
            meta.addItemFlags(ItemFlag.values());
        });
        return it;
    }

    @Override
    public Inventory getInventory() {
        return inv;
    }
}
