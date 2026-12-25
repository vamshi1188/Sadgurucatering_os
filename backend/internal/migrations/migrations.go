package migrations

import (
	"fmt"
	"net/url"
	"os"
	"strconv"
	"strings"

	"github.com/golang-migrate/migrate/v4"
	_ "github.com/golang-migrate/migrate/v4/database/postgres"
	_ "github.com/golang-migrate/migrate/v4/source/file"
)

func Up(databaseURL, migrationsPath string) error {
	if databaseURL == "" {
		return fmt.Errorf("database URL is required")
	}

	if migrationsPath == "" {
		return fmt.Errorf("migrations path is required")
	}

	sourceURL := (&url.URL{
		Scheme: "file",
		Path:   migrationsPath,
	}).String()

	migration, err := migrate.New(
		sourceURL,
		databaseURL,
	)
	if err != nil {
		return fmt.Errorf("initialize migration: %w", err)
	}

	defer func() {
		_, _ = migration.Close()
	}()

	if err := migration.Up(); err != nil && err != migrate.ErrNoChange {
		return fmt.Errorf("run migrations: %w", err)
	}

	return nil
}
func Down(databaseURL, migrationsPath string) error {
	if databaseURL == "" {
		return fmt.Errorf("database URL is required")
	}

	if migrationsPath == "" {
		return fmt.Errorf("migrations path is required")
	}

	sourceURL := (&url.URL{
		Scheme: "file",
		Path:   migrationsPath,
	}).String()

	migration, err := migrate.New(
		sourceURL,
		databaseURL,
	)
	if err != nil {
		return fmt.Errorf("initialize migration: %w", err)
	}

	defer func() {
		_, _ = migration.Close()
	}()

	if err := migration.Steps(-1); err != nil && err != migrate.ErrNoChange {
		return fmt.Errorf("rollback migration: %w", err)
	}

	return nil
}

// Latest derives the expected schema from the migration source used for Up.
func Latest(dir string) (int, error) {
	files, err := os.ReadDir(dir)
	if err != nil {
		return 0, err
	}
	latest := 0
	for _, file := range files {
		if file.IsDir() || !strings.HasSuffix(file.Name(), ".up.sql") {
			continue
		}
		prefix, _, _ := strings.Cut(file.Name(), "_")
		version, err := strconv.Atoi(prefix)
		if err != nil || version < 1 {
			return 0, fmt.Errorf("invalid migration %s", file.Name())
		}
		latest = max(latest, version)
	}
	if latest == 0 {
		return 0, fmt.Errorf("no migrations found in %s", dir)
	}
	return latest, nil
}
