# eXo Platform Docker image <!-- omit in toc -->

![Docker Stars](https://img.shields.io/docker/stars/exoplatform/exo-enterprise.svg) - ![Docker Pulls](https://img.shields.io/docker/pulls/exoplatform/exo-enterprise.svg)

| Image                                                       | JDK | eXo Platform             |
| ----------------------------------------------------------- | --- | ------------------------ |
| exoplatform/exo-enterprise:alpine                           | 25  | 8.0.x Enterprise edition (Alpine) |
| exoplatform/exo-enterprise:latest                           | 25  | 8.0.x Enterprise edition |
| exoplatform/exo-enterprise:7.2_latest                       | 21  | 7.2.x Enterprise edition |
| exoplatform/exo-enterprise:7.1_latest                       | 21  | 7.1.x Enterprise edition |
| exoplatform/exo-enterprise:7.0_latest                       | 21  | 7.0.x Enterprise edition |

Alpine release tags carry an `-alpine` suffix, for example `8.0.0-M01_0-alpine`.

> **Multi-Architecture Support**: Starting from version `7.2.0-M27`, eXo Platform Docker images are built for both `linux/amd64` and `linux/arm64` architectures. This allows running eXo Platform on Apple Silicon (M1/M2/M3), AWS Graviton, and other ARM64-based systems. Previous versions (7.0.x and 7.1.x) are amd64 only.

The image is compatible with the following databases system :  `MySQL` (default) / `HSQLDB` / `PostgreSQL`

- [Configuration options](#configuration-options)
  - [Secret / Sensitive Environment Variables](#secret--sensitive-environment-variables)
  - [Add-ons](#add-ons)
  - [Patches](#patches)
  - [JVM](#jvm)
  - [Frontend proxy](#frontend-proxy)
  - [Tomcat](#tomcat)
  - [Data on disk](#data-on-disk)
  - [Database](#database)
    - [MySQL](#mysql)
  - [ElasticSearch](#elasticsearch)
  - [Matrix](#matrix)
  - [LDAP / Active Directory](#ldap--active-directory)
  - [Mail](#mail)
  - [JMX](#jmx)
  - [Remote Debugging](#remote-debugging)
  - [Self-Signed Certifcates import](#Self-Signed-Certifcates-import)
  - [Rememberme Token Expiration](#rememberme-token-expiration)
  - [Cluster](#cluster)
  - [Reward Wallet](#reward-wallet)
  - [Agenda](#agenda)
  - [License](#license)
  - [exo.properties](#exoproperties)
    - [Secrets in exo.properties](#secrets-in-exoproperties)
- [Testing](#testing)
- [Image build](#image-build)
- [Image Signature](#image-signature)

## Configuration options

All the following options can be defined with standard Docker `-e` parameter

```bash
docker run -e MY_ENV_VARIABLE="value" ... exoplatform/exo-enterprise
```

or Docker Compose way of defining environment variables

```yaml
version: '2'
services:
...
  exo:
    image: exoplatform/exo-enterprise
    environment:
...
      EXO_ADDONS_LIST: exo-jdbc-driver-postgresql
      EXO_PATCHES_LIST:
      EXO_PATCHES_CATALOG_URL:
      EXO_ES_HOST: search
...
```

### Secret / Sensitive Environment Variables

Some environment variables contain sensitive information such as passwords, API keys, or private keys. Hardcoding these values in your Docker commands or Compose files is **not recommended**. You can manage them securely using one of the following approaches:

- **Docker secrets** (recommended for Swarm / Compose v3+), accessible inside the container as files.
- **Environment files** (`.env`) with restricted permissions, referenced in Compose.
- **_SEC_ / _FILE convention**, where variables can load values from files.

#### `_SEC_` Prefix and `_FILE` Suffix

For sensitive variables, you can use the `_SEC_` prefix in combination with `_FILE`. The container will automatically read the file content and populate the corresponding **regular environment variable**.

**Priority:** Direct environment variables take precedence over file-based secrets. If a regular variable is already set, the file-based secret will be ignored. This ensures explicit configuration always overrides mounted secrets.

**Force override:** To force file-based secrets to override direct environment variables (e.g., for testing or debugging), use the `_FORCE` suffix:

```bash
EXO_SEC_DB_PASSWORD_FILE_FORCE=true
```

**Example variables:**

```text
EXO_DB_PASSWORD
EXO_SEC_DB_PASSWORD_FILE=/run/secrets/exo_db_password
EXO_SEC_DB_PASSWORD_FILE_FORCE=true

EXO_MAIL_SMTP_PASSWORD
EXO_SEC_MAIL_SMTP_PASSWORD_FILE=/run/secrets/exo_mail_smtp_password
EXO_SEC_MAIL_SMTP_PASSWORD_FILE_FORCE=true

EXO_JMX_PASSWORD
EXO_SEC_JMX_PASSWORD_FILE=/run/secrets/exo_jmx_password
EXO_SEC_JMX_PASSWORD_FILE_FORCE=true

EXO_REWARDS_WALLET_ADMIN_KEY
EXO_SEC_REWARDS_WALLET_ADMIN_KEY_FILE=/run/secrets/exo_rewards_wallet_key
EXO_SEC_REWARDS_WALLET_ADMIN_KEY_FILE_FORCE=true

```

**How it works:**

The container checks if the _SEC_ + _FILE variant exists and if the corresponding regular environment variable is **not already set** (unless `_FORCE` is enabled). If conditions are met, it reads the content of the file and sets the regular environment variable automatically.

This allows eXo to always use standard environment variable names, while keeping secrets securely stored in files.

**Example 1: Only file-based secret provided**

```bash
# Set only the file reference
EXO_SEC_DB_PASSWORD_FILE=/run/secrets/exo_db_password
# File /run/secrets/exo_db_password contains "supersecret"
```

Inside the container, the following will be set automatically:

```bash
EXO_DB_PASSWORD="supersecret"
```

**Example 2: Direct variable takes priority**

```bash
# Set both direct variable and file reference
EXO_DB_PASSWORD="custom-value"
EXO_SEC_DB_PASSWORD_FILE=/run/secrets/exo_db_password
# File /run/secrets/exo_db_password contains "supersecret"
```

Inside the container, the direct value is preserved:

```bash
EXO_DB_PASSWORD="custom-value"  # File content is ignored
```

**Example 3: Force override with _FORCE**

```bash
# Set direct variable and file reference with force
EXO_DB_PASSWORD="custom-value"
EXO_SEC_DB_PASSWORD_FILE=/run/secrets/exo_db_password
EXO_SEC_DB_PASSWORD_FILE_FORCE=true
# File /run/secrets/exo_db_password contains "supersecret"
```

Inside the container, the file value overrides:

```bash
EXO_DB_PASSWORD="supersecret"  # File content overrides due to _FORCE
```

### Root password at the first start

eXo Platform 8.0 and later. By default nothing changes: the platform's own behaviour applies (the account creation form). These variables give the `root` account a password instead. They only act on a platform that was never set up: an existing instance keeps its password.

| VARIABLE                 | MANDATORY | DEFAULT VALUE | DESCRIPTION |
|--------------------------|-----------|---------------|-------------|
| EXO_ROOT_PASSWORD_RANDOM | NO        | -             | `true` generates a password, written to `/srv/exo/bootstrap/root-password` (readable by its owner only), to be changed at the first sign-in |
| EXO_ROOT_PASSWORD_FILE   | NO        | -             | absolute path of a file in the container (a Docker secret, 1 KB at most) holding the password. It takes priority over the random one |

The password is generated when the portal is first opened in a browser, not at startup; until then the health check does not answer 200, as with the account creation form. Then read it with:

```bash
docker exec <container> cat /srv/exo/bootstrap/root-password
```

### Add-ons

Some add-ons are already installed in eXo image but you can install other one or remove some of the pre-installed one :

| VARIABLE                 | MANDATORY | DEFAULT VALUE | DESCRIPTION                                                                                   |
| ------------------------ | --------- | ------------- | --------------------------------------------------------------------------------------------- |
| EXO_ADDONS_LIST          | NO        | -             | commas separated list of add-ons to install (ex: exo-jdbc-driver-postgresql:2.5.6)              |
| EXO_ADDONS_REMOVE_LIST   | NO        | -             | commas separated list of add-ons to uninstall (ex: exo-jdbc-driver-mysql) |
| EXO_ADDONS_CATALOG_URL   | NO        | -             | The url of a valid eXo Catalog                                                                |
| EXO_ADDONS_CONFLICT_MODE | NO        | -             | decision to make in case of file conflicts (overwrite, ignore or fail)                        |
| EXO_ADDONS_NOCOMPAT_MODE | NO        | false         | decision to allow to install incompatible addon |
| EXO_ADDONS_INSTALL_TIMEOUT | NO        | 120         | timeout to install an addon (in seconds) |

### Patches

Patches can be deployed in eXo image :

| VARIABLE                | MANDATORY | DEFAULT VALUE | DESCRIPTION                                                                                      |
| ----------------------- | --------- | ------------- | ------------------------------------------------------------------------------------------------ |
| EXO_PATCHES_LIST        | NO        | -             | commas separated list of patches to install (ex: patch-7.0.0:1,patch-7.0.0:2)                    |
| EXO_PATCHES_CATALOG_URL | YES       | -             | The url of a valid eXo Patches Catalog (mandatory if something is specified in EXO_PATCHES_LIST) |

### JVM

The standard eXo Platform environment variables can be used :

| VARIABLE                   | MANDATORY | DEFAULT VALUE | DESCRIPTION                                                                                      |
| -------------------------- | --------- | ------------- | ------------------------------------------------------------------------------------------------ |
| EXO_JVM_SIZE_MIN           | NO        | `512m`        | specify the jvm minimum allocated memory size (-Xms parameter)                                   |
| EXO_JVM_SIZE_MAX           | NO        | `3g`          | specify the jvm maximum allocated memory size (-Xmx parameter)                                   |
| EXO_JVM_PERMSIZE_MAX       | NO        | `256m`        | (Java 7) specify the jvm maximum allocated memory to Permgen (-XX:MaxPermSize parameter)         |
| EXO_JVM_METASPACE_SIZE_MAX | NO        | `512m`        | (Java 8+) specify the jvm maximum allocated memory to MetaSpace (-XX:MaxMetaspaceSize parameter) |
| EXO_JVM_USER_LANGUAGE      | NO        | `en`          | specify the jvm locale for langage (-Duser.language parameter)                                   |
| EXO_JVM_USER_REGION        | NO        | `US`          | specify the jvm local for region (-Duser.region parameter)                                       |
| EXO_JVM_LOG_GC_ENABLED     | NO        | `false`       | activate the JVM GC log file generation (location: $EXO_LOG_DIR/platform-gc.log)               |

INFO: This list is not exhaustive (see eXo Platform documentation or {EXO_HOME}/bin/setenv.sh for more parameters)

### Frontend proxy

The following environment variables must be passed to the container to configure Tomcat proxy settings:

| VARIABLE        | MANDATORY | DEFAULT VALUE | DESCRIPTION                                                                                                                                |
| --------------- | --------- | ------------- | ------------------------------------------------------------------------------------------------------------------------------------------ |
| EXO_PROXY_VHOST | NO        | `localhost`   | specify the virtual host name to reach eXo Platform                                                                                        |
| EXO_PROXY_PORT  | NO        | -             | which port to use on the proxy server ? (if empty it will automatically defined regarding EXO_PROXY_SSL value : true => 443 / false => 80) |
| EXO_PROXY_SSL   | NO        | `true`        | is ssl activated on the proxy server ? (true / false)                                                                                      |

### Tomcat

The following environment variables can be passed to the container to configure Tomcat settings

| VARIABLE               | MANDATORY | DEFAULT VALUE | DESCRIPTION                                                                  |
| ---------------------- | --------- | ------------- | ---------------------------------------------------------------------------- |
| EXO_HTTP_THREAD_MAX    | NO        | `200`         | maximum number of threads in the tomcat http connector                       |
| EXO_HTTP_THREAD_MIN    | NO        | `10`          | minimum number of threads ready in the tomcat http connector                 |
| EXO_HTTP_HEADER_MAX    | NO        | `8192`        | maximum size (in bytes) allowed for the HTTP request headers in the Tomcat HTTP connector.                 |
| EXO_ACCESS_LOG_ENABLED | NO        | `false`       | activate Tomcat access log with combine format and a daily log file rotation |
| EXO_GZIP_ENABLED       | NO        | `true`        | activate Tomcat Gzip compression for assets mimetypes                        |
| EXO_CONNECTION_TIMEOUT | NO        | `20000`       | Tomcat Connection timeout                                                    |
| EXO_SESSION_TIMEOUT    | NO        | `30`          | Tomcat session timeout (minutes)                                             |
| EXO_LOADING_PAGE       | NO        | `true`        | serve a loading page on the HTTP port while the platform starts (true / false) |

The loading page is served on the HTTP port while the platform starts (animated progress, 503 + `Retry-After`, reloads itself when the platform answers). Set `EXO_LOADING_PAGE=false` to restore the previous behavior (port closed until the platform is up): a TCP-level probe then sees the node up only when it is ready, whereas with the loading page a probe must wait for a non-503 answer. Its logo and colors can be replaced by mounting `logo.png`, `logo-dark.png` and `branding.properties` in `/etc/exo/loading`.

#### Valves and Listeners <!-- omit in toc -->

A file containing the list of valves and listeners can be attached to the container in the path {{/etc/exo/host.yml}}. If a file is specified, the default valves and listeners configuration will be overridden.

> **Health check:** the image's `HEALTHCHECK` probes `http://localhost:8080/healthcheck`, served by `io.meeds.platform.server.tomcat.healthcheck.HealthCheckValve`. A `host.yml` replaces every default valve, so it must list this valve **first**, before any `RemoteIpValve`, otherwise the container stays `unhealthy`.

The file format is :

```yaml
components:
  - type: Valve
    className: org.acme.myvalves.WithoutAttributes
  - type: Valve
    className: org.acme.myvalves.WithAttributes
    attributes:
      - name: param1
        value: value1
      - name: param2
        value: value2
  - type: Listener
    className: org.acme.mylistener.WthAttributes
    attributes:
      - name: param1
        value: value1
      - name: param2
        value: value2
```

#### Health check <!-- omit in toc -->

The image declares a Docker `HEALTHCHECK` (every 30s, 300s start period) that calls `http://localhost:8080/healthcheck` from inside the container. The endpoint is provided by the platform's `HealthCheckValve` and is configured with these environment variables (set them on the container, they reach the JVM through `setenv.sh`):

| VARIABLE               | MANDATORY | DEFAULT value | Description |
|------------------------|-----------|---------------|-------------|
| EXO_HEALTHCHECK        | NO        | `true`        | Enables the endpoint. With `false` the probe gets a 404: also disable the image's health check (`docker run --no-healthcheck`, or `healthcheck: { disable: true }` in Compose). |
| EXO_HEALTHCHECK_ALLOW  | NO        | `127.0.0.1,::1` | Addresses allowed to call the endpoint. The list replaces the default and **must keep `127.0.0.1,::1`**, otherwise the in-container probe gets a 403. |
| EXO_HEALTHCHECK_DEEP   | NO        | `true`        | Also checks the database and search dependencies. Set it to `false` where an orchestrator restarts containers whose probe fails, so that a dependency outage does not restart a healthy platform. |

### Data on disk

The following environment variables must be passed to the container in order to work :

| VARIABLE                   | MANDATORY | DEFAULT VALUE                | DESCRIPTION                                                                                           |
| -------------------------- | --------- | ---------------------------- | ------------------------------------------------------------------------------------------------------|
| EXO_DATA_DIR               | NO        | `/srv/exo`                   | the directory to store eXo Platform data                                                              |
| EXO_JCR_STORAGE_DIR        | NO        | `${EXO_DATA_DIR}/jcr/values` | the directory to store eXo Platform JCR values data                                                   |
| EXO_JCR_FS_STORAGE_ENABLED | NO        | Default value of eXo Server  | Whether to store JCR Binary files in RDBMS or File system. Possible values: true (=FS) OR false (=DB) |
| EXO_FILE_STORAGE_DIR       | NO        | `${EXO_DATA_DIR}/files`      | the directory to store eXo Platform data                                                              |
| EXO_FILE_STORAGE_TYPE      | NO        | Default value of eXo Server  | Whether to store Files API Binary files in RDBMS or File system. Possible values: rdbms OR fs         |
| EXO_FILE_STORAGE_RETENTION | NO        | `30`                         | the number of days to keep deleted files on disk before definitively remove it from the disk          |
| EXO_UPLOAD_MAX_FILE_SIZE   | NO        | `200`                        | maximum authorized size for file upload in MB.                                                        |
| EXO_FILE_UMASK             | NO        | `0022`                       | the umask used for files generated by eXo                                                             |

### Database

The following environment variables must be passed to the container in order to work :

| VARIABLE                  | MANDATORY | DEFAULT VALUE | DESCRIPTION                                                                           |
| ------------------------- | --------- | ------------- | ------------------------------------------------------------------------------------- |
| EXO_DB_TYPE               | NO        | `mysql`       | mysql / hsqldb / pgsql                                                                |
| EXO_DB_HOST               | NO        | `mysql`       | the host to connect to the database server                                            |
| EXO_DB_PORT               | NO        | `3306`        | the port to connect to the database server                                            |
| EXO_DB_NAME               | NO        | `exo`         | the name of the database / schema to use                                              |
| EXO_DB_USER               | NO        | `exo`         | the username to connect to the database                                               |
| EXO_DB_PASSWORD           | YES       | -             | the password to connect to the database                                               |
| EXO_DB_POOL_IDM_INIT_SIZE | NO        | `5`           | the init size of IDM datasource pool                                                  |
| EXO_DB_POOL_IDM_MAX_SIZE  | NO        | `20`          | the max size of IDM datasource pool                                                   |
| EXO_DB_POOL_JCR_INIT_SIZE | NO        | `5`           | the init size of JCR datasource pool                                                  |
| EXO_DB_POOL_JCR_MAX_SIZE  | NO        | `20`          | the max size of JCR datasource pool                                                   |
| EXO_DB_POOL_JPA_INIT_SIZE | NO        | `5`           | the init size of JPA datasource pool                                                  |
| EXO_DB_POOL_JPA_MAX_SIZE  | NO        | `20`          | the max size of JPA datasource pool                                                   |
| EXO_DB_TIMEOUT            | NO        | `60`          | the number of seconds to wait for database availability before cancelling eXo startup |

#### MySQL

| VARIABLE             | MANDATORY | DEFAULT VALUE | DESCRIPTION                                                                                       |
| -------------------- | --------- | ------------- | ------------------------------------------------------------------------------------------------- |
| EXO_DB_MYSQL_USE_SSL | NO        | `false`       | connecting securely to MySQL using SSL (see MySQL Connector/J documentation for useSSL parameter) |

### ElasticSearch

The following environment variables should be passed to the container in order to configure the search feature :

| VARIABLE                | MANDATORY | DEFAULT VALUE  | DESCRIPTION                                                                                                                                                                                                                                                                    |
| ----------------------- | --------- | -------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| EXO_ES_SCHEME           | NO        | `http`         | the elasticsearch server scheme to use from the eXo Platform server jvm perspective (http / https).                                                                                                                                                                            |
| EXO_ES_HOST             | NO        | `localhost`    | the elasticsearch server hostname to use from the eXo Platform server jvm perspective.                                                                                                                                                                                         |
| EXO_ES_PORT             | NO        | `9200`         | the elasticsearch server port to use from the eXo Platform server jvm perspective.                                                                                                                                                                                             |
| EXO_ES_USERNAME         | NO        | -              | the username to connect to the elasticsearch server (if authentication is activated on the external elasticsearch).                                                                                                                                                            |
| EXO_ES_PASSWORD         | NO        | -              | the password to connect to the elasticsearch server (if authentication is activated on the external elasticsearch).                                                                                                                                                            |
| EXO_ES_INDEX_REPLICA_NB | NO        | `0`            | the number of replicat for elasticsearch indexes (leave 0 if you don't have an elasticsearch cluster).                                                                                                                                                                         |
| EXO_ES_INDEX_SHARD_NB   | NO        | `0`            | the number of shard for elasticsearch indexes.                                                                                                                                                                                                                                 |
| EXO_ES_TIMEOUT          | NO        | `60`           | the number of seconds to wait for elasticsearch availability before cancelling eXo startup                                                                                                                                                     |

### Matrix

The following environment variables should be passed to the container in order to configure the matrix chat feature :

| VARIABLE              | MANDATORY | DEFAULT VALUE | DESCRIPTION                                                                                  |
| --------------------- | --------- | ------------- | -------------------------------------------------------------------------------------------- |
| `EXO_WAIT_FOR_MATRIX` | No        | `false`       | Enables or disables the wait check for Matrix server availability during startup.            |
| `EXO_MATRIX_HOST`     | No        | `matrix`      | Hostname or IP address of the Matrix server.                                                 |
| `EXO_MATRIX_PORT`     | No        | `8008`        | Port for the Matrix client API (non-TLS).                                                    |
| `EXO_MATRIX_TIMEOUT`  | No        | `30`          | Maximum number of seconds to wait for the Matrix server to become available before aborting. |

### LDAP / Active Directory

The following environment variables should be passed to the container in order to configure the ldap connection pool :

| VARIABLE               | MANDATORY | DEFAULT VALUE | DESCRIPTION                                                                                                                                  |
| ---------------------- | --------- | ------------- | -------------------------------------------------------------------------------------------------------------------------------------------- |
| EXO_LDAP_POOL_DEBUG    | NO        | -             | the level of debug output to produce. Valid values are "fine" (trace connection creation and removal) and "all" (all debugging information). |
| EXO_LDAP_POOL_TIMEOUT  | NO        | `60000`       | the number of milliseconds that an idle connection may remain in the pool without being closed and removed from the pool.                    |
| EXO_LDAP_POOL_MAX_SIZE | NO        | `100`         | the maximum number of connections per connection identity that can be maintained concurrently.                                               |

### Mail

The following environment variables should be passed to the container in order to configure the mail server configuration to use :

| VARIABLE               | MANDATORY | DEFAULT VALUE             | DESCRIPTION                                         |
| ---------------------- | --------- | ------------------------- | --------------------------------------------------- |
| EXO_MAIL_FROM          | NO        | `noreply@exoplatform.com` | "from" field of emails sent by eXo platform         |
| EXO_MAIL_SMTP_HOST     | NO        | `localhost`               | SMTP Server hostname                                |
| EXO_MAIL_SMTP_PORT     | NO        | `25`                      | SMTP Server port                                    |
| EXO_MAIL_SMTP_STARTTLS | NO        | `false`                   | true to enable the secure (TLS) SMTP. See RFC 3207. |
| EXO_MAIL_SMTP_USERNAME | NO        | -                         | authentication username for smtp server (if needed) |
| EXO_MAIL_SMTP_PASSWORD | NO        | -                         | authentication password for smtp server (if needed) |
| EXO_SMTP_SSL_ENABLED   | NO        | `false`                   | true to enable SSL connection                       |
| EXO_MAIL_SSL_SOCKETFACTORY_PORT   | NO        | `${EXO_MAIL_SMTP_PORT}`                   | ssl socketfactory port (default smtp port)                     |
| EXO_SMTP_SSL_PROTOCOLS | NO        | -                         | tls version for smtp server (if needed) |


### JMX

The following environment variables should be passed to the container in order to configure JMX :

| VARIABLE                    | MANDATORY | DEFAULT VALUE | DESCRIPTION                                                                                                                               |
| --------------------------- | --------- | ------------- | ----------------------------------------------------------------------------------------------------------------------------------------- |
| EXO_JMX_ENABLED             | NO        | `true`        | activate JMX listener                                                                                                                     |
| EXO_JMX_RMI_REGISTRY_PORT   | NO        | `10001`       | JMX RMI Registry port                                                                                                                     |
| EXO_JMX_RMI_SERVER_PORT     | NO        | `10002`       | JMX RMI Server port                                                                                                                       |
| EXO_JMX_RMI_SERVER_HOSTNAME | NO        | `localhost`   | JMX RMI Server hostname                                                                                                                   |
| EXO_JMX_USERNAME            | NO        | -             | a username for JMX connection (if no username is provided, the JMX access is unprotected)                                                 |
| EXO_JMX_PASSWORD            | NO        | -             | a password for JMX connection (if no password is specified a random one will be generated and stored in /opt/exo/conf/jmxremote.password) |

With the default parameters you can connect to JMX with `service:jmx:rmi://localhost:10002/jndi/rmi://localhost:10001/jmxrmi` without authentication.

### Remote Debugging

The following environment variables should be passed to the container in order to enable remote debugging mode :

| VARIABLE                    | MANDATORY | DEFAULT VALUE | DESCRIPTION                                                                                                                               |
| --------------------------- | --------- | ------------- | ----------------------------------------------------------------------------------------------------------------------------------------- |
| EXO_DEBUG_ENABLED           | NO        | `false`       | enable remote debugging listener                                                                                                                     |
| EXO_DEBUG_PORT              | NO        | `8000`        | Remote debugging port

### Self-Signed Certifcates Import

The following environment variables should be passed to the container in order to import self-signed certficates :

| VARIABLE                          | MANDATORY | DEFAULT VALUE | DESCRIPTION                                                                                                                                                         |
| --------------------------------- | --------- | ------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| EXO_SELFSIGNEDCERTS_HOSTS         | NO        | -             | commas separated list of self-certificates hostname to import to keystore                               |
| EXO_SELFSIGNEDCERTS_STRICT_MODE   | NO        | `false`       | Strict mode for importing certificates (Abort the server startup if ssl certificate import fails) |
| EXO_CACERTS                       | NO        | ``            | Path to the custom Java cacerts keystore |
| EXO_CACERTS_STOREPASS             | NO        | `changeit`    | Custom Java cacerts store password |

### Rememberme Token Expiration

The following environment variables should be passed to the container in order to specify rememberme token expiration :

| VARIABLE                                        | MANDATORY | DEFAULT VALUE | DESCRIPTION                                                                                                                               |
| ------------------------------------------------| --------- | ------------- | ----------------------------------------------------------------------------------------------------------------------------------------- |
| EXO_TOKEN_REMEMBERME_EXPIRATION_VALUE           | NO        | `7`          | Number of unit expiration delay                                                                                                                     |
| EXO_TOKEN_REMEMBERME_EXPIRATION_UNIT            | NO        | `DAY`        | Unit of token expiration `DAY`, `HOUR`, `MINUTE`, `SECOND`

### Cluster

The following environment variables should be passed to the container in order to configure the cluster :

| VARIABLE              | MANDATORY | DEFAULT VALUE    | DESCRIPTION                                                                                                                                                                                                                                                           |
| --------------------- | --------- | ---------------- | --------------------------------------------------------------------------------------------------------------                                                                                                                                                        |
| EXO_CLUSTER           | NO        | `false`          | Activate the cluster mode                                                                                                                                                                                                                                             |
| EXO_CLUSTER_NODE_NAME | NO        | the container id | Node name to use in the cluster for this node (ex: node1)                                                                                                                                                                                                             |
| EXO_CLUSTER_HOSTS     | NO        | -                | space separated list of cluster hosts definitions (ex: name=node1,http_protocol=http,address=node1.cluster.local,http_port=8080,tcp1_port=7800,tcp2_port=7900 name=node2,http_protocol=http,address=node1.cluster.local,http_port=8080,tcp1_port=7800,tcp2_port=7900) |

### Reward Wallet

The following environment variables should be passed to the container in order to configure eXo Rewards wallet:

| VARIABLE                                      | MANDATORY | DEFAULT VALUE                                                    | DESCRIPTION                                                                                                                                                                                                                       |
|-----------------------------------------------|-----------|------------------------------------------------------------------|-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| EXO_REWARDS_WALLET_ADMIN_KEY                  | YES       | `changeThisKey`                                                  | password used to encrypt the Admin wallet’s private key stored in database. If its value is modified after server startup, the private key of admin wallet won’t be decrypted anymore, preventing all administrative operations   |
| EXO_REWARDS_WALLET_ADMIN_PRIVATE_KEY                  | NO       |                                                  | Admin wallet's private key. When set, it allows to apply an existant admin wallet in the new created instance |
| EXO_REWARDS_WALLET_ACCESS_PERMISSION          | NO        |                                                 | to restrict access to wallet application to a group of users (ex: member:/spaces/internal_space)                                                                                                                                  |
| EXO_REWARDS_WALLET_NETWORK_ID                 | NO        | `1` (mainnet)                                                    | ID of the Ethereum network to use (see: <https://github.com/ethereum/EIPs/blob/master/EIPS/eip-155.md#list-of-chain-ids>)                                                                                                         |
| EXO_REWARDS_WALLET_NETWORK_ENDPOINT_HTTP      | NO        | `https://mainnet.infura.io/v3/a1ac85aea9ce4be88e9e87dad7c01d40`  | https url to access to the Ethereum API for the chosen network id                                                                                                                                                                 |
| EXO_REWARDS_WALLET_NETWORK_ENDPOINT_WEBSOCKET | NO        | `wss://mainnet.infura.io/ws/v3/a1ac85aea9ce4be88e9e87dad7c01d40` | wss url to access to the Ethereum API for the chosen network id                                                                                                                                                                   |
| EXO_REWARDS_WALLET_TOKEN_ADDRESS              | NO        | `0xc76987d43b77c45d51653b6eb110b9174acce8fb`                     | address of the contract for the official rewarding token promoted by eXo                                                                                                                                                         | 
| EXO_REWARDS_WALLET_NETWORK_CRYPTOCURRENCY              | NO        |                     | When not set, the cryptocurrency is got from the contract   |
| EXO_REWARDS_WALLET_TOKEN_SYMBOL              | NO        |                     | When not set, the token's symbol is got from the contract   |
                                                                                                 |

### Agenda

The following environment variables should be passed to the container in order to configure eXo Agenda remote connectors:

| VARIABLE                                      | MANDATORY | DEFAULT VALUE  | DESCRIPTION                                                                                                                                                                                                                                                                                                                              |
|-----------------------------------------------|-----------|----------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| EXO_AGENDA_GOOGLE_CONNECTOR_ENABLED           | NO        | `true`         | Whether to enable or not users to connect their personal Agenda to eXo Agenda or not.                                                                                                                                                                                                                                                    |
| EXO_AGENDA_GOOGLE_CONNECTOR_CLIENT_API_KEY    | NO        |                | This Client API key has to be provided when turning `on` Google Remote Connector for users. In fact, the users requests to google account will use this key to be able to retrieve information from their account. ( See https://developers.google.com/calendar/auth )                                                                   |
| EXO_AGENDA_OFFICE_CONNECTOR_ENABLED           | NO        | `true`         | Whether to enable or not users to connect their personal Agenda to eXo Agenda or not.                                                                                                                                                                                                                                                    |
| EXO_AGENDA_OFFICE_CONNECTOR_CLIENT_API_KEY    | NO        |                | This Client API key has to be provided when turning `on` Office Remote Connector for users. In fact, the users requests to Office 365 Outlook account will use this key to be able to retrieve information from their account. ( See https://docs.microsoft.com/en-us/azure/active-directory/develop/v2-oauth2-client-creds-grant-flow ) |

### License

The eXo Platform license file location must be `/etc/exo/license.xml`

### exo.properties

As specified in [eXo documentation](https://docs.exoplatform.org/), an external `exo.properties` file can be used to fine tune some aspect of eXo Platform. In that case you have to create an `exo.properties` file on the host filesystem and bind mount it in the docker image :

- Docker way

```bash
docker run ... -v /absolute/path/to/exo.properties:/etc/exo/exo.properties:ro ... exoplatform/exo-enterprise
```

- docker-compose.yml way

```yaml
version: '2'
services:
...
  exo:
    image: exoplatform/exo-enterprise
...
    volumes:
      - /absolute/path/to/exo.properties:/etc/exo/exo.properties:ro
...
```

In order to prevent misconfiguration issues while using `exo.properties`. an empty check can be ensured by `EXO_STRICT_CHECK_CONF` (`true` or `false` (default)) before server startup.

#### Secrets in exo.properties

Docker secrets are mounted as files, so a sensitive value (a password...) can't be written in a mounted `exo.properties`. A value of the form `secret-file:/path/to/file` is replaced by the content of that file, without its trailing line breaks:

```properties
exo.email.smtp.password=secret-file:/run/secrets/smtp_password
```

- This applies to the files listed in `properties.urls` (such as `/etc/exo/exo.properties`), not to the file given by `properties.url` / `exo.properties.url`, whose values are used as is.
- A missing or unreadable file is handled according to the mode (the content is never logged):
  - **Lenient mode** (default): the error is logged and the entry is ignored. The property keeps any value set earlier (by a previous file of `properties.urls`), or its default, and the server starts.
  - **Strict mode**: the startup fails, so the server doesn't start with a missing secret. Enable it with the environment variable `EXO_PROPERTIES_SECRET_FILE_STRICT=true` (default `false`), which sets `exo.properties.secretFile.strict=true` in `/etc/exo/docker.properties` when the container is created for the first time. The system property can also be set as a `-D` JVM option, or in any file listed before the one holding the secrets.
- The strict flag (`exo.properties.secretFile.strict`) is read before each file of `properties.urls` and only applies to the files listed after the one that sets it: do **not** set it in the same `exo.properties` that holds the secrets (the root container ignores it, then the portal container fails and answers 503).
- A `${...}` reference to a `secret-file:` property is only reliable when the secret comes from a later file of `properties.urls`.

| VARIABLE                           | MANDATORY | DEFAULT VALUE | DESCRIPTION                                                                                                          |
| ---------------------------------- | --------- | ------------- | -------------------------------------------------------------------------------------------------------------------- |
| EXO_PROPERTIES_SECRET_FILE_STRICT  | NO        | `false`       | fail the startup when a `secret-file:` value of `exo.properties` can't be read (`true`), instead of ignoring it (`false`) |

For environment variables, see [Secret / Sensitive Environment Variables](#secret--sensitive-environment-variables).

## Testing

The prerequisites are :

- internet access
- Docker Engine 20.10+
- Docker Compose v2 (`docker compose`)
- 4GB of available RAM + 1GB of disk

We provide some docker-compose files for testing various configurations in the test folder

```bash
# eXo Platform 7.0 + MySQL
docker compose -f test/docker-compose-70-mysql.yml -p exo70mysql up

# eXo Platform 7.0 + PostgreSQL
docker compose -f test/docker-compose-70-pgsql.yml -p exo70pgsql up

# eXo Platform 7.1 + MySQL
docker compose -f test/docker-compose-71-mysql.yml -p exo71mysql up

# eXo Platform 7.1 + PostgreSQL
docker compose -f test/docker-compose-71-pgsql.yml -p exo71pgsql up

# eXo Platform 7.2 + MySQL
docker compose -f test/docker-compose-72-mysql.yml -p exo72mysql up

# eXo Platform 7.2 + PostgreSQL
docker compose -f test/docker-compose-72-pgsql.yml -p exo72pgsql up

# eXo Platform 8.0 + MySQL
docker compose -f test/docker-compose-80-mysql.yml -p exo80mysql up

# eXo Platform 8.0 + PostgreSQL
docker compose -f test/docker-compose-80-pgsql.yml -p exo80pgsql up
```

When everything is started you can use :

- <http://localhost> for eXo Platform access
- <http://localhost/mail> to see all the mails sent by eXo platform

## Image build

The simplest way to build this image is to use default values :

    docker build -t exoplatform/exo-enterprise .

This will produce an image with the current eXo Platform enterprise version and the bundled JDBC driver add-ons.

A [`docker-bake.hcl`](docker-bake.hcl) is also provided for `docker buildx bake` (nothing is pushed unless you pass `--push`):

    docker buildx bake              # host arch, loaded into the local docker as exoplatform/exo-enterprise:local
    docker buildx bake multiarch    # amd64 + arm64 with SBOM and provenance attestations, build cache only
    EXO_VERSION=8.8.0-M01 docker buildx bake   # override the version (default: the Dockerfile's EXO_VERSION)
    docker buildx build --check .   # lint the Dockerfile

| ARGUMENT NAME    | MANDATORY | DEFAULT VALUE                        | DESCRIPTION                                                   |
| ---------------- | --------- | ------------------------------------ | ------------------------------------------------------------- |
| ADDONS           | NO        | `exo-jdbc-driver-mysql:2.3.1 exo-jdbc-driver-postgresql:2.5.6` | a space separated list of add-ons to install                  |
| EXO_VERSION      | NO        | latest stable version                | the full version number of the eXo Platform to package        |
| DOWNLOAD_URL     | NO        | public download url                  | the full url where the eXo Platform binary must be downloaded |
| DOWNLOAD_USER    | NO        | -                                    | a username to use for downloading the eXo Platform binary     |
| ARCHIVE_BASE_DIR | NO        | platform-${EXO_VERSION}              | Platform directory in the archive used for the installation   |
| EXO_ZIP_SHA256   | NO        | published `${DOWNLOAD_URL}.sha256`   | expected sha256 checksum of the downloaded archive, overriding the checksum eXo publishes alongside the release; the build fails if it doesn't match |
| VCS_REF          | NO        | -                                    | git commit sha recorded in the `org.opencontainers.image.revision` label |
| BUILD_DATE       | NO        | -                                    | RFC3339 build timestamp recorded in the `org.opencontainers.image.created` label |

If you want to bundle a particular list of add-ons :

```bash
docker build \
  --build-arg ADDONS="exo-jdbc-driver-postgresql:2.5.6 exo-staging-extension:2.6.0" \
  -t exoplatform/exo-enterprise:my_version .
```

If you want to build a particular version of eXo Platform just pass the good arguments :

```bash
docker build \
  --build-arg EXO_VERSION=4.3.1 \
  -t exoplatform/exo-enterprise:4.3.1 .
```

If you want to specify an alternate public download url :

```bash
docker build \
  --build-arg DOWNLOAD_URL=http://my.host/my-own-download-link.zip \
  -t exoplatform/exo-enterprise:my_version .
```

If you want to specify an alternate authenticated download url :

```bash
docker build \
  --build-arg DOWNLOAD_URL=http://my.host/my-own-download-link.zip \
  --build-arg DOWNLOAD_USER=my-username
  -t exoplatform/exo-enterprise:my_version .
```

The password will be required during the build at the download step.

For a non-interactive/CI build, pass the password as a [BuildKit secret](https://docs.docker.com/build/building/secrets/) instead so it never ends up in the build output or image layers:

```bash
docker build \
  --secret id=download_password,src=./download-password.txt \
  --build-arg DOWNLOAD_URL=http://my.host/my-own-download-link.zip \
  --build-arg DOWNLOAD_USER=my-username \
  -t exoplatform/exo-enterprise:my_version .
```

## Image Signature

eXo Enterprise docker images are signed with [cosign](https://github.com/sigstore/cosign) tool from Docker Hub.

In order to verify the signature of the eXo Enterprise docker image, please install the "cosign" command line tool. Then please follow these instructions:

1. Download the public key from <https://www.exoplatform.com/security/container-signing> and save it to `cosign.pub` file:

    ```text
    -----BEGIN PUBLIC KEY-----
    MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEgYKR7SoWbXjHya1Bc2Ih3kX8wv8w
    Y7StaVsRXzbcIL0jECiKzKarPxQQ69uVmZ6c0JEVQhBeN9w3pr75D4o2/A==
    -----END PUBLIC KEY-----
    ```

2. Execute the following command:

    ```bash
    cosign verify --key cosign.pub exoplatform/exo-enterprise:<tag>
    ```

    *Example:*

    ```bash
    cosign verify --key cosign.pub exoplatform/exo-enterprise:7.2.1_0
    ```

    Output:

    ```json
    [{"critical":{"identity":{"docker-reference":"index.docker.io/exoplatform/exo-enterprise"},"image":{"docker-manifest-digest":"sha256:566a2fb402e6d39ee0b9644c3c939a8e399531be14776fc196691eb70c58105f"},"type":"cosign container image signature"},"optional":{"Bundle":{"SignedEntryTimestamp":"MEQCIExcjRoxvKnCZzNag2TDIN+xe2uqRzjYTS696U8ezJxBAiBCFpmqKju4LEoU9hIl5aFYcQg0TCiSQTy04tMM3qJHOw==","Payload":{"body":"eyJhcGlWZXJzaW9uIjoiMC4wLjEiLCJraW5kIjoiaGFzaGVkcmVrb3JkIiwic3BlYyI6eyJkYXRhIjp7Imhhc2giOnsiYWxnb3JpdGhtIjoic2hhMjU2IiwidmFsdWUiOiJiOTY5M2M1OWZiMjhlYWMxNTZmNjFkYTU2YzYwMDFjZTVlNmY3YTY1ODg0NjI2Y2Q1OTM0OTA1MTEyY2IyZjMxIn19LCJzaWduYXR1cmUiOnsiY29udGVudCI6Ik1FVUNJUUR5VU5hdG1VS28wdWFOcDVyVVpqdUk1cERDY293OHlHaHBpRGdiZWFZNXh3SWdDamdrMERkd2hldERFUG5sMHdZRnVrZFpGeC9KLyt1aHhtelVMTExDQWgwPSIsInB1YmxpY0tleSI6eyJjb250ZW50IjoiTFMwdExTMUNSVWRKVGlCUVZVSk1TVU1nUzBWWkxTMHRMUzBLVFVacmQwVjNXVWhMYjFwSmVtb3dRMEZSV1VsTGIxcEplbW93UkVGUlkwUlJaMEZGWjFsTFVqZFRiMWRpV0dwSWVXRXhRbU15U1dnemExZzRkM1k0ZHdwWk4xTjBZVlp6VWxoNlltTkpUREJxUlVOcFMzcExZWEpRZUZGUk5qbDFWbTFhTm1Nd1NrVldVV2hDWlU0NWR6TndjamMxUkRSdk1pOUJQVDBLTFMwdExTMUZUa1FnVUZWQ1RFbERJRXRGV1MwdExTMHRDZz09In19fX0=","integratedTime":1785423004,"logIndex":2291368533,"logID":"c0d23d6ad406973f9559f3ba2d1ca01f84147d8ffc5b8445c224f98b9591801d"}}}}]
    ```

### Notation (Notary Project)

The images published on Docker Hub (`exoplatform/exo-enterprise`) and on `ghcr.io/exoplatform/exo-enterprise` are also signed with [Notation](https://notaryproject.dev) (Notary Project), as an alternative to cosign. One signature covers every tag pointing at the same digest.

To verify an image, install the `notation` command line tool, then:

1. Download the eXo signing certificate ([`notation-signing.crt`](https://raw.githubusercontent.com/exo-docker/exo-enterprise/develop/notation-signing.crt), also published at <https://www.exoplatform.com/security/container-signing-notation.crt>) and check its fingerprint:

    ```bash
    openssl x509 -in notation-signing.crt -noout -fingerprint -sha256
    ```

    ```text
    sha256 Fingerprint=8C:A6:2F:D8:F3:3D:45:C4:47:F2:35:82:2A:08:20:89:70:95:DE:CF:0F:04:5A:0C:C8:96:20:D8:2E:76:9C:4E
    ```

    Then add it to a trust store:

    ```bash
    notation cert add --type ca --store exo notation-signing.crt
    ```

2. Import a trust policy that scopes the certificate to the eXo Enterprise images (`trustpolicy.json`):

    ```json
    {
      "version": "1.0",
      "trustPolicies": [{
        "name": "exo",
        "registryScopes": ["docker.io/exoplatform/exo-enterprise", "ghcr.io/exoplatform/exo-enterprise"],
        "signatureVerification": {"level": "strict"},
        "trustStores": ["ca:exo"],
        "trustedIdentities": ["*"]
      }]
    }
    ```

    ```bash
    notation policy import trustpolicy.json
    ```

3. Verify the image:

    ```bash
    notation verify docker.io/exoplatform/exo-enterprise:<tag>
    ```
