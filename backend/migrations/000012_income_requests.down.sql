DO $$
BEGIN
    IF EXISTS (SELECT FROM income_requests) THEN
        RAISE EXCEPTION 'income retry history exists, refusing rollback';
    END IF;
END $$;
DROP TABLE income_requests;
