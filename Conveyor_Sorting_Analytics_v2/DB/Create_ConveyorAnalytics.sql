/*
    Conveyor Sorting and Production Analytics | V2
    SQL Server Express | Run the whole file in a new SSMS query window.

    New installation: use an account that can create a database and tables.
    Existing installation: missing tables and indexes are added. Rows are retained.
    This file contains no sample records, server logins or passwords.
    In Ignition, point the Gateway connection to ConveyorAnalytics.
    Set conveyorStats.DATABASE to the connection name, for example "ConveyorDB".
*/
USE [master];
GO

SET NOCOUNT ON;
SET IMPLICIT_TRANSACTIONS OFF;
IF @@TRANCOUNT <> 0
    THROW 51000, 'Use a new query window with no open transaction.', 1;

IF DB_ID(N'ConveyorAnalytics') IS NULL
BEGIN
    EXEC(N'CREATE DATABASE [ConveyorAnalytics]');
    PRINT N'Created ConveyorAnalytics.';
END;
GO

USE [ConveyorAnalytics];
GO

-- Guard against a failed database switch or a partial selection in SSMS.
IF DB_NAME() <> N'ConveyorAnalytics' OR @@TRANCOUNT <> 0
    THROW 51001, 'Open a fresh window and run the entire setup for ConveyorAnalytics.', 1;

SET NOCOUNT ON;
SET XACT_ABORT ON;

BEGIN TRY
    BEGIN TRANSACTION;

    -- One row per observed increase. Qty can exceed one between samples.
    IF OBJECT_ID(N'dbo.Production_Records', N'U') IS NULL
    BEGIN
        CREATE TABLE dbo.Production_Records (
            EventId     varchar(36)   NOT NULL PRIMARY KEY,
            ProjectName nvarchar(255) NOT NULL,
            DayKey      char(10)      NOT NULL,
            ObservedMs  bigint        NOT NULL,
            Result      varchar(12)   NOT NULL CHECK (Result IN ('Good', 'Reject')),
            Qty         int           NOT NULL CHECK (Qty > 0),
            CounterEnd  int           NOT NULL,
            InBox       int           NOT NULL
        );
    END;

    -- The same EventId is updated as a stop progresses and when it ends.
    IF OBJECT_ID(N'dbo.Downtime_Records', N'U') IS NULL
    BEGIN
        CREATE TABLE dbo.Downtime_Records (
            EventId     varchar(36)   NOT NULL PRIMARY KEY,
            ProjectName nvarchar(255) NOT NULL,
            DayKey      char(10)      NOT NULL,
            StartMs     bigint        NOT NULL,
            LastMs      bigint        NOT NULL,
            Reason      varchar(32)   NOT NULL,
            StatusText  varchar(16)   NOT NULL,
            CHECK (LastMs >= StartMs)
        );
    END;

    -- Validate existing installations before creating indexes.
    -- A failed check leaves the existing table definitions and records intact.
    IF EXISTS (
        SELECT 1
        FROM (VALUES
            (N'dbo.Production_Records', N'EventId'),
            (N'dbo.Production_Records', N'ProjectName'),
            (N'dbo.Production_Records', N'DayKey'),
            (N'dbo.Production_Records', N'ObservedMs'),
            (N'dbo.Production_Records', N'Result'),
            (N'dbo.Production_Records', N'Qty'),
            (N'dbo.Production_Records', N'CounterEnd'),
            (N'dbo.Production_Records', N'InBox'),
            (N'dbo.Downtime_Records', N'EventId'),
            (N'dbo.Downtime_Records', N'ProjectName'),
            (N'dbo.Downtime_Records', N'DayKey'),
            (N'dbo.Downtime_Records', N'StartMs'),
            (N'dbo.Downtime_Records', N'LastMs'),
            (N'dbo.Downtime_Records', N'Reason'),
            (N'dbo.Downtime_Records', N'StatusText')
        ) AS RequiredColumns(TableName, ColumnName)
        WHERE NOT EXISTS (
            SELECT 1
            FROM sys.columns AS c
            WHERE c.object_id = OBJECT_ID(RequiredColumns.TableName, N'U')
              AND c.name = RequiredColumns.ColumnName
        )
    )
        THROW 51002, 'An existing table is missing a required V2 column. Check the schema before proceeding.', 1;

    IF NOT EXISTS (
        SELECT 1 FROM sys.indexes
        WHERE object_id = OBJECT_ID(N'dbo.Production_Records')
          AND name = N'IX_Conveyor_Production_ByDay'
    )
    BEGIN
        CREATE INDEX IX_Conveyor_Production_ByDay
        ON dbo.Production_Records (ProjectName, DayKey, ObservedMs DESC);
    END;

    IF NOT EXISTS (
        SELECT 1 FROM sys.indexes
        WHERE object_id = OBJECT_ID(N'dbo.Downtime_Records')
          AND name = N'IX_Conveyor_Downtime_ByDay'
    )
    BEGIN
        CREATE INDEX IX_Conveyor_Downtime_ByDay
        ON dbo.Downtime_Records (ProjectName, DayKey, StartMs DESC);
    END;

    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;

SELECT DB_NAME() AS DatabaseName,
       N'Ready' AS SetupStatus,
       (SELECT COUNT_BIG(*) FROM dbo.Production_Records) AS ProductionRows,
       (SELECT COUNT_BIG(*) FROM dbo.Downtime_Records) AS DowntimeRows;
GO
