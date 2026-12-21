import QtQuick
import QtTest
import "../service/sysinfo.js" as Sys
import "fixtures/tigerlake.js" as Tiger

// Turning bin/edge-drawers-sysinfo's text into readings. Expected values are
// read by hand from the raw text, not recomputed the way the code does it.
TestCase {
    name: "Sysinfo"

    // a snapshot from sections; anything not given is absent
    function snap(sections) {
        let t = "@conf 100 4 4096\n@uptime " + (sections.uptime || "100.00") + "\n";
        for (const k of ["stat", "mem", "net", "procs", "df", "temps", "gpu"])
            if (sections[k] !== undefined) t += "@" + k + "\n" + sections[k] + "\n";
        if (sections.battery !== undefined) t += "@battery BAT0\n" + sections.battery + "\n";
        return Sys.parse(t + "@end\n");
    }

    // ── one snapshot ──
    function test_real_snapshot() {
        const s = Sys.parse(Tiger.text);
        compare(s.cpu.total, 10096682);
        compare(s.cpu.idle, 9915116);                 // idle + iowait
        compare(s.mem.total, 16109624 * 1024);
        compare(s.mem.avail, 10286480 * 1024);
        compare(s.net.rx, 485221964);                 // enp48s0 (0) + wlan0
        compare(s.net.tx, 164317409);
        compare(s.disks.map(d => d.mount).join(" "), "/ /home");   // /boot left out
        compare(s.disks[1].size, 452189298688);
        compare(s.disks[1].used, 212833189888);
        compare(s.cpuTemp, 53);                        // coretemp package, not acpitz
        compare(s.gpu.kind, "nvidia");
        compare(s.gpu.state, "awake");
        compare(s.gpu.usage, 0);
        compare(s.gpu.temp, 48);
        compare(s.battery.charge, 100);
        compare(s.battery.status, "Not charging");
        compare(s.battery.watts, 0);
    }

    function test_process_names_with_spaces_and_brackets() {
        const s = Sys.parse(Tiger.text);
        compare(s.procs["4242"].name, "Web Content");
        compare(s.procs["4242"].ticks, 10000);          // utime 9000 + stime 1000
        compare(s.procs["4242"].rss, 65536 * 4096);
        compare(s.procs["777"].name, "weird) name)");
        compare(s.procs["777"].ticks, 100);
    }

    function test_sleeping_nvidia_gpu_is_asleep_without_numbers() {
        const s = snap({ gpu: "nvidia|suspended|" });
        compare(s.gpu.state, "asleep");
        compare(s.gpu.usage, null);
    }

    function test_missing_hardware_is_null() {
        const s = snap({ stat: "cpu  1 0 1 10 0 0 0 0 0 0", gpu: "", temps: "acpitz||40000" });
        compare(s.gpu, null);
        compare(s.battery, null);
        compare(s.cpuTemp, 40);                         // only acpitz: still a CPU-ish reading
    }

    function test_battery_power_data() {
        return [
            // 15 W either way: 15 000 000 uW, or 1.25 A at 12 V
            { tag: "reports power", text: "POWER_SUPPLY_STATUS=Discharging\nPOWER_SUPPLY_CAPACITY=50\nPOWER_SUPPLY_POWER_NOW=15000000\nPOWER_SUPPLY_ENERGY_NOW=30000000\nPOWER_SUPPLY_ENERGY_FULL=60000000" },
            { tag: "reports current", text: "POWER_SUPPLY_STATUS=Discharging\nPOWER_SUPPLY_CAPACITY=50\nPOWER_SUPPLY_CURRENT_NOW=1250000\nPOWER_SUPPLY_VOLTAGE_NOW=12000000\nPOWER_SUPPLY_CHARGE_NOW=2500000\nPOWER_SUPPLY_CHARGE_FULL=5000000" },
        ];
    }
    function test_battery_power(data) {
        const b = snap({ battery: data.text }).battery;
        compare(b.watts, 15);
        compare(b.minutesLeft, 120);                    // 30 Wh at 15 W
    }

    function test_battery_minutes_left_data() {
        return [
            { tag: "charging: time to full", status: "Charging", want: 120 },        // 30 Wh to go at 15 W
            { tag: "full: no time", status: "Full", want: null },
            { tag: "no draw: no time", status: "Discharging", power: 0, want: null },
        ];
    }
    function test_battery_minutes_left(data) {
        const p = data.power === undefined ? 15000000 : data.power;
        const b = snap({ battery: "POWER_SUPPLY_STATUS=" + data.status + "\nPOWER_SUPPLY_CAPACITY=50\nPOWER_SUPPLY_POWER_NOW=" + p
            + "\nPOWER_SUPPLY_ENERGY_NOW=30000000\nPOWER_SUPPLY_ENERGY_FULL=60000000" }).battery;
        compare(b.minutesLeft, data.want);
    }

    function test_cpu_temperature_source_data() {
        return [
            { tag: "AMD Tctl", temps: "acpitz||30000\nk10temp|Tctl|61500", want: 61.5 },
            { tag: "Intel package over cores", temps: "coretemp|Core 0|70000\ncoretemp|Package id 0|65000", want: 65 },
            { tag: "nothing known", temps: "nvme|Composite|40000", want: null },
        ];
    }
    function test_cpu_temperature_source(data) {
        compare(snap({ temps: data.temps }).cpuTemp, data.want);
    }

    // a device mounted twice (btrfs subvolumes) is one row, at its shortest mount
    function test_one_row_per_device() {
        const s = snap({ df: "/dev/nvme0n1p2 btrfs 100 40 /home\n/dev/nvme0n1p2 btrfs 100 40 /\n/dev/sda1 ext4 50 10 /mnt/data" });
        compare(s.disks.map(d => d.mount).join(" "), "/ /mnt/data");
    }

    // ── two snapshots, 2 s apart on a 4-thread machine (800 ticks of CPU) ──
    function proc(pid, name, ticks, start) { return pid + " (" + name + ") S 1 1 1 0 -1 0 0 0 0 0 " + ticks + " 0 0 0 20 0 1 0 " + (start || 1) + " 0 10 0"; }
    function pair(a, b) { return Sys.diff(snap(a), snap(Object.assign({ uptime: "102.00" }, b))); }

    function test_cpu_usage_is_busy_share_of_the_interval() {
        // 400 ticks passed, 200 of them idle or iowait
        const r = pair({ stat: "cpu  100 0 100 700 100 0 0 0 0 0" }, { stat: "cpu  250 0 150 850 150 0 0 0 0 0" });
        compare(r.cpu, 50);
    }

    function test_network_speed_data() {
        return [
            { tag: "bytes per second", a: "wlan0 1000 500", b: "wlan0 3000 1500", down: 1000, up: 500 },
            { tag: "counter reset is not negative", a: "wlan0 9000 9000", b: "wlan0 100 100", down: 0, up: 0 },
        ];
    }
    function test_network_speed(data) {
        const r = pair({ net: data.a }, { net: data.b });
        compare(r.down, data.down);
        compare(r.up, data.up);
    }

    function test_top_three_processes_by_cpu() {
        const before = [proc(1, "idle", 50), proc(2, "build", 1000), proc(3, "Web Content", 500), proc(4, "shell", 10)].join("\n");
        const after = [proc(1, "idle", 50), proc(2, "build", 1400), proc(3, "Web Content", 580), proc(4, "shell", 18)].join("\n");
        const top = pair({ procs: before }, { procs: after }).top;
        compare(top.map(p => p.name).join(","), "build,Web Content,shell");
        compare(top.map(p => p.cpu).join(","), "50,10,1");
        compare(top[0].rss, 10 * 4096);
    }

    // a pid reused by a new process must not count the old one's ticks
    function test_reused_pid_and_new_process_are_not_counted_as_old_ones() {
        const r = pair({ procs: proc(9, "old", 5000, 100) }, { procs: [proc(9, "new", 5100, 900), proc(10, "fresh", 300, 950)].join("\n") });
        verify(r.top.every(p => p.cpu <= 100), JSON.stringify(r.top));
        compare(r.top.filter(p => p.name === "new").length, 0);
    }

    function test_first_tick_has_no_rates() {
        const r = Sys.diff(null, snap({ stat: "cpu  1 0 1 10 0 0 0 0 0 0", net: "wlan0 10 10" }));
        compare(r.cpu, null);
        compare(r.down, null);
        compare(r.top.length, 0);
    }

    function test_snapshots_at_the_same_moment_have_no_rates() {
        const a = snap({ net: "wlan0 10 10", stat: "cpu  1 0 1 10 0 0 0 0 0 0" });
        const r = Sys.diff(a, a);
        compare(r.cpu, null);
        compare(r.down, null);
    }

    // runtime power management off ("unsupported") means always on, not asleep
    function test_gpu_power_states_data() {
        return [
            { tag: "suspended", status: "suspended", want: "asleep" },
            { tag: "suspending", status: "suspending", want: "asleep" },
            { tag: "active", status: "active", want: "awake" },
            { tag: "no runtime power management", status: "unsupported", want: "awake" },
        ];
    }
    function test_gpu_power_states(data) {
        compare(snap({ gpu: "nvidia|" + data.status + "|5, 40" }).gpu.state, data.want);
    }

    // network shares, FUSE mounts and zram are not disks
    function test_only_block_devices_are_disks() {
        const s = snap({ df: "/dev/nvme0n1p2 ext4 100 40 /\nserver:/share nfs4 900 100 /mnt/nas\nsshfs#me@host: fuse.sshfs 900 100 /mnt/ssh\n/dev/zram1 ext4 50 1 /tmp/z" });
        compare(s.disks.map(d => d.mount).join(" "), "/");
    }
}
