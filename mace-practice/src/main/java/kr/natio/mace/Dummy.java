package kr.natio.mace;

import org.bukkit.Location;
import org.bukkit.Material;
import org.bukkit.attribute.AttributeInstance;
import org.bukkit.enchantments.Enchantment;
import org.bukkit.entity.Husk;
import org.bukkit.inventory.EntityEquipment;
import org.bukkit.inventory.ItemStack;

/** 맞아도 안 죽고 안 밀리는 과녁. */
final class Dummy {
    private static final String[] ARMOR = {null, "DIAMOND_", "NETHERITE_", "NETHERITE_"};
    private static final double[] SPEED = {0, 0.05, 0.12};
    private static final double SWING = 5;

    private final int armor, move;
    private Location base;
    private double phase;
    private Husk husk;
    private int missing;

    Dummy(Location base, int armor, int move, double phase) {
        this.base = base;
        this.armor = armor;
        this.move = move;
        this.phase = phase;
        spawn();
    }

    private void spawn() {
        husk = base.getWorld().spawn(base, Husk.class, h -> {
            h.setAdult();
            h.setAI(false);
            h.setSilent(true);
            h.setCollidable(false);
            h.setPersistent(false);
            h.setRemoveWhenFarAway(false);
            h.setCanPickupItems(false);
            AttributeInstance max = MacePractice.maxHealth(h);
            max.setBaseValue(1024);
            h.setHealth(max.getValue());
            EntityEquipment eq = h.getEquipment();
            eq.clear();
            if (ARMOR[armor] != null) {
                eq.setHelmet(piece("HELMET"));
                eq.setChestplate(piece("CHESTPLATE"));
                eq.setLeggings(piece("LEGGINGS"));
                eq.setBoots(piece("BOOTS"));
            }
        });
    }

    private ItemStack piece(String part) {
        ItemStack it = new ItemStack(Material.valueOf(ARMOR[armor] + part));
        it.editMeta(m -> {
            m.setUnbreakable(true);
            if (armor == 3) m.addEnchant(Enchantment.PROTECTION, 4, true);
        });
        return it;
    }

    void tick() {
        // 멀리 날아가 청크가 내려가면 사라지므로 다시 세운다.
        // 갓 세운 더미도 청크가 준비될 때까지는 무효로 나오니 1초는 기다린다.
        if (husk.isValid()) {
            missing = 0;
        } else {
            if (++missing >= 20) {
                missing = 0;
                husk.remove();
                spawn();
            }
            return;
        }
        if (move == 0) return;
        phase += SPEED[move];
        // 속도(칸/틱)가 일정하도록 삼각파로 왕복
        double period = SWING * 4;
        double t = ((phase % period) + period) % period;
        double off = t < SWING ? t : t < SWING * 3 ? SWING * 2 - t : t - period;
        husk.teleport(base.clone().add(off, 0, 0));
    }

    void heal() {
        husk.setHealth(MacePractice.maxHealth(husk).getValue());
    }

    void moveTo(Location l) {
        base = l;
        if (husk.isValid()) husk.teleport(l);
    }

    boolean is(org.bukkit.entity.Entity e) {
        return husk.getUniqueId().equals(e.getUniqueId());
    }

    Location location() {
        return husk.getLocation();
    }

    void remove() {
        husk.remove();
    }
}
