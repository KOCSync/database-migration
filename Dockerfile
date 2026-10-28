FROM liquibase/liquibase:4.33

COPY --chown=liquibase:liquibase changelog /liquibase/changelog
COPY --chmod=755 migrate.sh /liquibase/migrate.sh

ENV LIQUIBASE_SHOW_BANNER=false
ENTRYPOINT ["/liquibase/migrate.sh"]
