# Conveyor Sorting and Production Analytics

A ControlLogix PLC routes simulated parts to a shipping box or a reject chute. Operators use Ignition Perspective to run the station, check production by time and result, and identify the longest stops. With SQL Server enabled, a Jython script saves production counts and downtime events for later analysis.

**Studio 5000 v35 · ControlLogix 1756-L81E · Ladder Logic · Ignition Perspective · Jython · SQL Server Express**

![Overview showing a part travelling to the sort sensor, seven accepted parts and one reject](docs/overview.png)

*The HMI previews use the V2 view layouts and simulated values. The three analytics views use the project's built-in sample data. The ladder images come from the Studio 5000 printout.*

## From a sensor signal to a production record

1. **Identify the part.** The PLC captures the reject selection at the entry photoeye. Changing the switch later cannot reroute a part already on the belt.
2. **Confirm the exit.** A good exit increments both the good total and the box count. A reject counts only after the pusher returns home and the reject photoeye detects the part. The tenth good part blocks further feeding until the operator changes the box.
3. **Record the change.** The Ignition script samples the counters and records positive changes in `dbo.Production_Records` when SQL logging is enabled. A counter increase of three produces one row with a quantity of three. The daily total therefore uses `SUM(Qty)`.

<details>
<summary>See the reject sequence and the counting logic</summary>

The pusher extends at step 50. The reject counter still reads zero because the part has yet to reach the reject exit.

![Pusher extending to divert a rejected part](docs/reject-routing.png)

In `SortCycle`, rungs 15–19 qualify the two exits and update the three counters.

![Studio 5000 ladder logic for FinishGood, FinishBad and the counter updates](docs/plc-logic.png)

</details>

## Production and downtime

The sample day has **12 confirmed exits**. Ten good parts and two rejects give an **83.3% yield**. The dashboard groups output into three-hour intervals and shows the PLC counters alongside the daily totals.

![Production Dashboard with three-hour output groups, yield and station status](docs/production-dashboard.png)

<details>
<summary>Trace the two rejects in Production History</summary>

Select the date and choose **Reject** to narrow the table. The daily totals stay visible. Each row includes the observation time, quantity, PLC counter and box count.

![Production History showing the latest eight of twelve sample records](docs/production-history.png)

</details>

Four stops account for **three minutes** of observed downtime. Two F101 timeouts account for 80 seconds, the largest share at 44.4%. A manual pause accounts for 60 seconds and a full box for 40 seconds.

![Downtime Analysis showing durations, shares and the four individual stops](docs/downtime-analysis.png)

### How the station handles a jam

If a part fails to reach the sort photoeye before the travel timer expires, the PLC enters step 90 and records the interrupted step, fault code and elapsed time. If the photoeye detects the part on the same scan that the timer expires, the PLC accepts the arrival. F101 downtime includes the recovery period until the operator restarts the station.

<details>
<summary>Compare the F101 display with the PLC decision</summary>

![Active F101 at the five-second travel limit, with Reset fault available](docs/fault-f101.png)

![SortCycle rungs 5–9 showing arrival priority, timeout and fault capture](docs/plc-f101.png)

</details>

### Fault recovery and counter reset

**Reset fault** acknowledges a cleared jam. **Reset data** clears the three PLC counters and the previous fault details while retaining production and downtime history. The PLC accepts a data reset only when the station is clear and either idle or paused at the entry or full-box step.

<details>
<summary>See the reset confirmation and PLC acknowledgement</summary>

The operator confirms an empty box. The HMI sends `Cmd_ClearData` and reports success after `ClearSeq` advances and all six values read zero.

![Confirmation showing seven good parts, one reject and the previous F101 fault](docs/reset-confirmation.png)

![Successful reset showing empty counters and a stopped station](docs/reset-complete.png)

</details>

## Run the simulation

1. Open `Conveyor_Sorting_v2.L5X` in Studio 5000 v35. Save a new ACD, verify the controller and download to a compatible **simulated controller**.
2. Import `Conveyor_Sorting_Analytics_v2.zip` into Ignition. Map the controller tags under `[Conveyor_Sort]` using their original names. Include the writable `Cmd_ClearData` and read-only `ClearReady` and `ClearSeq`.
3. Open a Perspective session. Use **Conveyor** to return from any analytics page.

| Page | Route | Try it |
| --- | --- | --- |
| Overview | `/` | Start with the pusher home and the photoeyes clear. |
| Production Dashboard | `/production` | Select **Preview sample** to inspect the example totals. |
| Production History | `/history` | Filter by date and exit result. |
| Downtime Analysis | `/downtime` | Select **F101** to isolate arrival timeouts. |

**Try a jam and recovery.** With the line waiting at step 10, turn **Entry** on and off. Leave **At sort** off for five seconds at the default setting. When F101 appears, clear the photoeyes, confirm the pusher is home and press **Reset fault**, then **Start / Resume**. Open **Downtime** in live mode to inspect the recorded interval.

## SQL Server setup and verification

The exported project starts in **local file mode**. To store new records in SQL Server Express, follow the [database setup guide](database/README.md).

1. Run [Conveyor_Analytics_SQLServer.sql](database/Conveyor_Analytics_SQLServer.sql) in SQL Server Management Studio. It creates the `ConveyorAnalytics` database, tables and indexes if missing. Existing records stay in place.
2. Point the Ignition Gateway connection to `ConveyorAnalytics`. In the `conveyorStats` project script, set `DATABASE` to the **Gateway connection name**, for example `DATABASE = "ConveyorDB"`. Save and confirm **Recording / SQL Server** on the live dashboard.
3. Run [Verify_Analytics.sql](database/Verify_Analytics.sql) before and after each test below. Set `@ProjectName` and `@DayKey` to match the project and Edmonton date on the dashboard. The default query includes all projects and dates.

| Simulation test | Expected result in SQL Server |
| --- | --- |
| Complete one good exit and one reject exit. | Good and Reject each increase by one. Total increases by two. |
| Pause for a few seconds and resume. | A `Manual pause` record in `dbo.Downtime_Records` changes from `Open` to `Closed`. |
| Clear the PLC counters at an eligible stop. | Previous records remain available. The next confirmed exit adds one new unit. |

**If the tables are empty**, check the dashboard footer. **Recording / Local file** means the Gateway is saving to disk. Switching to SQL Server leaves earlier files in place. The first valid sample establishes a baseline, so complete a new exit to test logging. **Preview sample** shows example values that the script never writes to SQL Server.

### Sampling limits

Open views request samples every 500 ms. To collect data with all views closed, configure a Gateway timer to call `conveyorStats.tick()` every 500 ms. Brief stops can fall between samples. Production history tracks quantities by observation time and exit result, without individual part IDs.
