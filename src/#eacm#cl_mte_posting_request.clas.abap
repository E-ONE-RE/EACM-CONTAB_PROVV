CLASS /eacm/cl_mte_posting_request DEFINITION
  PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    TYPES:
      BEGIN OF ty_schedule_result,
        jobname  TYPE cl_apj_rt_api=>ty_jobname,
        jobcount TYPE cl_apj_rt_api=>ty_jobcount,
        start_at TYPE timestamp,
      END OF ty_schedule_result.

    CLASS-METHODS enqueue
      IMPORTING is_selection TYPE /eacm/cl_mte_posting=>ty_selection
      RETURNING VALUE(rv_count) TYPE i
      RAISING /eacm/cx_eacm_posting.
    CLASS-METHODS enqueue_request
      IMPORTING is_selection TYPE /eacm/cl_mte_posting=>ty_selection
      RETURNING VALUE(rv_uuid) TYPE sysuuid_x16
      RAISING /eacm/cx_eacm_posting.
    CLASS-METHODS save_pending.
    CLASS-METHODS clear_pending.
    CLASS-METHODS prepare_pending
      IMPORTING iv_max_requests TYPE i DEFAULT 20
      RAISING cx_apj_rt_content.
    CLASS-METHODS refresh_statuses.
    CLASS-METHODS schedule_processing_job
      IMPORTING iv_delay_seconds TYPE i DEFAULT 30
      RETURNING VALUE(rs_result) TYPE ty_schedule_result
      RAISING /eacm/cx_eacm_posting.

  PRIVATE SECTION.
    TYPES tt_request TYPE STANDARD TABLE OF /eacm/mte_req WITH EMPTY KEY.
    TYPES tt_filter TYPE STANDARD TABLE OF /eacm/mte_sel WITH EMPTY KEY.
    CLASS-DATA gt_request TYPE tt_request.
    CLASS-DATA gt_filter TYPE tt_filter.
    "UUID iniziale riservato al mutex DB della sola preparazione.
    CONSTANTS gc_guard_uuid TYPE sysuuid_x16 VALUE IS INITIAL.
    CLASS-METHODS restore_selection
      IMPORTING is_request TYPE /eacm/mte_req
      RETURNING VALUE(rs_selection) TYPE /eacm/cl_mte_posting=>ty_selection
      RAISING /eacm/cx_eacm_posting.
    CLASS-METHODS exception_text
      IMPORTING ix_error TYPE REF TO cx_root
      RETURNING VALUE(rv_text) TYPE string.
ENDCLASS.

CLASS /eacm/cl_mte_posting_request IMPLEMENTATION.
  METHOD enqueue.
    DATA(lv_uuid) = enqueue_request( is_selection ).
    rv_count = 1.
  ENDMETHOD.

  METHOD enqueue_request.
    "Nessuna lettura sorgenti / preparazione contabile nella richiesta RAP.
    IF is_selection-test_run = abap_true.
      RAISE EXCEPTION TYPE /eacm/cx_eacm_posting
        EXPORTING iv_text = 'La coda definitiva MTE non accetta richieste di test.'.
    ENDIF.
    TRY.
        rv_uuid = cl_system_uuid=>create_uuid_x16_static( ).
      CATCH cx_uuid_error INTO DATA(lx_uuid).
        RAISE EXCEPTION TYPE /eacm/cx_eacm_posting
          EXPORTING iv_text = lx_uuid->get_text( ).
    ENDTRY.
    DATA lv_now TYPE /eacm/mte_req-created_at.
    GET TIME STAMP FIELD lv_now.
    APPEND VALUE #(
      request_uuid         = rv_uuid
      status               = 'I'
      bukrs                = is_selection-company_code
      bldat                = is_selection-document_date
      budat                = is_selection-posting_date
      blart                = is_selection-accounting_document_type
      assignment_rule      = is_selection-assignment_rule
      assignment_reference = is_selection-assignment_reference
      text_rule            = is_selection-text_rule
      item_text            = is_selection-item_text
      use_doc_rate         = is_selection-use_document_date_rate
      external_reference   = is_selection-external_reference
      created_by           = sy-uname
      created_at           = lv_now
      changed_by           = sy-uname
      changed_at           = lv_now
      last_message         = 'Richiesta definitiva MTE in attesa di pianificazione'
    ) TO gt_request.
    LOOP AT is_selection-agent_range INTO DATA(ls_range_a).
      APPEND VALUE #( request_uuid = rv_uuid filter_kind = 'A'
        sequence_no = sy-tabix range_sign = ls_range_a-sign
        range_option = ls_range_a-option
        range_low = ls_range_a-low range_high = ls_range_a-high
      ) TO gt_filter.
    ENDLOOP.
    LOOP AT is_selection-agent_type_range INTO DATA(ls_range_t).
      APPEND VALUE #( request_uuid = rv_uuid filter_kind = 'T'
        sequence_no = sy-tabix range_sign = ls_range_t-sign
        range_option = ls_range_t-option
        range_low = ls_range_t-low range_high = ls_range_t-high
      ) TO gt_filter.
    ENDLOOP.
    LOOP AT is_selection-sales_org_range INTO DATA(ls_range_s).
      APPEND VALUE #( request_uuid = rv_uuid filter_kind = 'S'
        sequence_no = sy-tabix range_sign = ls_range_s-sign
        range_option = ls_range_s-option
        range_low = ls_range_s-low range_high = ls_range_s-high
      ) TO gt_filter.
    ENDLOOP.
    LOOP AT is_selection-commission_class_range INTO DATA(ls_range_c).
      APPEND VALUE #( request_uuid = rv_uuid filter_kind = 'C'
        sequence_no = sy-tabix range_sign = ls_range_c-sign
        range_option = ls_range_c-option
        range_low = ls_range_c-low range_high = ls_range_c-high
      ) TO gt_filter.
    ENDLOOP.
    LOOP AT is_selection-billing_document_range INTO DATA(ls_range_b).
      APPEND VALUE #( request_uuid = rv_uuid filter_kind = 'B'
        sequence_no = sy-tabix range_sign = ls_range_b-sign
        range_option = ls_range_b-option
        range_low = ls_range_b-low range_high = ls_range_b-high
      ) TO gt_filter.
    ENDLOOP.
    LOOP AT is_selection-facsimile_period_range INTO DATA(ls_range_f).
      APPEND VALUE #( request_uuid = rv_uuid filter_kind = 'F'
        sequence_no = sy-tabix range_sign = ls_range_f-sign
        range_option = ls_range_f-option
        range_low = ls_range_f-low range_high = ls_range_f-high
      ) TO gt_filter.
    ENDLOOP.
  ENDMETHOD.

  METHOD clear_pending.
    CLEAR: gt_request, gt_filter.
  ENDMETHOD.

  METHOD save_pending.
    DATA(lt_request) = gt_request.
    DATA(lt_filter) = gt_filter.
    clear_pending( ).
    IF lt_request IS INITIAL.
      RETURN.
    ENDIF.

    "Solo parametri e filtri: nessuna lettura ZPRDP o preparazione contabile.
    "La transazione e il commit sono gestiti dal framework RAP.
    INSERT /eacm/mte_req FROM TABLE @lt_request.
    IF lt_filter IS NOT INITIAL.
      INSERT /eacm/mte_sel FROM TABLE @lt_filter.
    ENDIF.
    TRY.
        DATA ls_schedule TYPE ty_schedule_result.
        TEST-SEAM schedule_post_job.
          ls_schedule = schedule_processing_job( ).
        END-TEST-SEAM.
        DATA(lv_message) = |Job MTE schedulato: { ls_schedule-jobname }/{ ls_schedule-jobcount }. Preparazione e contabilizzazione in background.|.
        LOOP AT lt_request INTO DATA(ls_request).
          UPDATE /eacm/mte_req SET last_message = @lv_message
            WHERE request_uuid = @ls_request-request_uuid.
        ENDLOOP.
      CATCH cx_root INTO DATA(lx_schedule).
        lv_message = |Pianificazione MTE non riuscita: { exception_text( lx_schedule ) }|.
        LOOP AT lt_request INTO ls_request.
          "Resta I: un job successivo puo acquisire la richiesta salvata.
          UPDATE /eacm/mte_req SET last_message = @lv_message
            WHERE request_uuid = @ls_request-request_uuid.
        ENDLOOP.
    ENDTRY.
  ENDMETHOD.

  METHOD restore_selection.
    rs_selection = VALUE #(
      test_run                 = abap_false
      defer_status_update      = abap_true
      company_code             = is_request-bukrs
      document_date            = is_request-bldat
      posting_date             = is_request-budat
      accounting_document_type = is_request-blart
      assignment_rule          = is_request-assignment_rule
      assignment_reference     = is_request-assignment_reference
      text_rule                = is_request-text_rule
      item_text                = is_request-item_text
      use_document_date_rate   = is_request-use_doc_rate
      external_reference       = is_request-external_reference ).
    DATA lt_filter TYPE tt_filter.
    TEST-SEAM read_post_filters.
      SELECT * FROM /eacm/mte_sel
        WHERE request_uuid = @is_request-request_uuid
        ORDER BY filter_kind, sequence_no
        INTO TABLE @lt_filter.
    END-TEST-SEAM.
    LOOP AT lt_filter INTO DATA(ls_filter).
      CASE ls_filter-filter_kind.
        WHEN 'A'.
          APPEND VALUE #( sign = ls_filter-range_sign option = ls_filter-range_option
            low = CONV /eacm/zpraa-zcdaz( ls_filter-range_low )
            high = CONV /eacm/zpraa-zcdaz( ls_filter-range_high ) )
            TO rs_selection-agent_range.
        WHEN 'T'.
          APPEND VALUE #( sign = ls_filter-range_sign option = ls_filter-range_option
            low = CONV /eacm/zpraa-ztpag( ls_filter-range_low )
            high = CONV /eacm/zpraa-ztpag( ls_filter-range_high ) )
            TO rs_selection-agent_type_range.
        WHEN 'S'.
          APPEND VALUE #( sign = ls_filter-range_sign option = ls_filter-range_option
            low = CONV /eacm/zprdp-vkorg( ls_filter-range_low )
            high = CONV /eacm/zprdp-vkorg( ls_filter-range_high ) )
            TO rs_selection-sales_org_range.
        WHEN 'C'.
          APPEND VALUE #( sign = ls_filter-range_sign option = ls_filter-range_option
            low = CONV /eacm/zprdp-zclpr( ls_filter-range_low )
            high = CONV /eacm/zprdp-zclpr( ls_filter-range_high ) )
            TO rs_selection-commission_class_range.
        WHEN 'B'.
          APPEND VALUE #( sign = ls_filter-range_sign option = ls_filter-range_option
            low = CONV /eacm/zprdp-vbeln( ls_filter-range_low )
            high = CONV /eacm/zprdp-vbeln( ls_filter-range_high ) )
            TO rs_selection-billing_document_range.
        WHEN 'F'.
          APPEND VALUE #( sign = ls_filter-range_sign option = ls_filter-range_option
            low = CONV /eacm/zprdp-zamcf( ls_filter-range_low )
            high = CONV /eacm/zprdp-zamcf( ls_filter-range_high ) )
            TO rs_selection-facsimile_period_range.
        WHEN OTHERS.
          RAISE EXCEPTION TYPE /eacm/cx_eacm_posting
            EXPORTING iv_text = 'Tipo filtro richiesta definitiva MTE non riconosciuto.'.
      ENDCASE.
    ENDLOOP.
  ENDMETHOD.

  METHOD prepare_pending.
    "Il record L non e una richiesta utente. Viene creato SOLO dal job,
    "per non far attendere la schermata mentre un altro job prepara i dati.
    DATA lt_guard TYPE tt_request.
    lt_guard = VALUE #( ( request_uuid = gc_guard_uuid status = 'L' ) ).
    INSERT /eacm/mte_req FROM TABLE @lt_guard ACCEPTING DUPLICATE KEYS.
    COMMIT WORK AND WAIT.

    DATA lv_processed TYPE i.
    DO.
      IF iv_max_requests > 0 AND lv_processed >= iv_max_requests.
        EXIT.
      ENDIF.
      DATA ls_request TYPE /eacm/mte_req.
      CLEAR ls_request.
      TRY.
          "ABAP Cloud: UPDATE acquisisce il lock DB del record tecnico.
          "Il lock dura fino al commit/rollback della sola preparazione.
          "Non protegge la contabilizzazione, che esegue commit separati.
          DATA lv_guard_now TYPE /eacm/mte_req-changed_at.
          GET TIME STAMP FIELD lv_guard_now.
          UPDATE /eacm/mte_req
            SET changed_at = @lv_guard_now
            WHERE request_uuid = @gc_guard_uuid AND status = 'L'.
          IF sy-subrc <> 0.
            RAISE EXCEPTION TYPE /eacm/cx_eacm_posting
              EXPORTING iv_text = 'Mutex preparazione MTE non disponibile.'.
          ENDIF.
          SELECT * FROM /eacm/mte_req
            WHERE status = 'I' AND request_uuid <> @gc_guard_uuid
            ORDER BY created_at, request_uuid
            INTO @ls_request UP TO 1 ROWS.
          ENDSELECT.
          IF sy-subrc <> 0.
            ROLLBACK WORK.
            EXIT.
          ENDIF.
          DATA(ls_selection) = restore_selection( ls_request ).
          DATA lv_count TYPE i.
          DATA lt_status TYPE /eacm/cl_mte_posting=>tt_job_status.
          CLEAR: lv_count, lt_status.
          TEST-SEAM prepare_post_request.
            NEW /eacm/cl_mte_posting( )->prepare_status_requests(
              EXPORTING is_selection = ls_selection
              IMPORTING ev_count = lv_count et_status = lt_status ).
          END-TEST-SEAM.
          LOOP AT lt_status INTO DATA(ls_status).
            UPDATE /eacm/job_mte SET request_uuid = @ls_request-request_uuid
              WHERE job_uuid = @ls_status-job_uuid.
            IF sy-subrc <> 0.
              RAISE EXCEPTION TYPE /eacm/cx_eacm_posting
                EXPORTING iv_text = 'Collegamento richiesta/documento MTE non riuscito.'.
            ENDIF.
          ENDLOOP.
          DATA lv_now TYPE /eacm/mte_req-changed_at.
          GET TIME STAMP FIELD lv_now.
          DATA(lv_status) = COND /eacm/mte_req-status(
            WHEN lv_count = 0 THEN 'C' ELSE 'P' ).
          DATA(lv_message) = COND string(
            WHEN lv_count = 0
            THEN 'Nessun nuovo documento MTE da elaborare: nessuna riga idonea o richieste gia presenti.'
            ELSE |Preparazione MTE completata: { lv_count } documenti in attesa di contabilizzazione. Esiti in JOB_MTE con questo REQUEST_UUID.| ).
          UPDATE /eacm/mte_req
            SET status = @lv_status, document_count = @lv_count,
                changed_by = @sy-uname, changed_at = @lv_now,
                last_message = @lv_message
            WHERE request_uuid = @ls_request-request_uuid.
          "Testate, sorgenti, correlazione e stato coda nella stessa LUW.
          COMMIT WORK AND WAIT.
        CATCH cx_root INTO DATA(lx_error).
          "Nessuna richiesta contabile parziale deve essere eseguita.
          ROLLBACK WORK.
          IF ls_request-request_uuid IS INITIAL.
            "Errore infrastrutturale: far fallire il job, senza ciclo infinito.
            RAISE EXCEPTION TYPE cx_apj_rt_content
              EXPORTING previous = lx_error.
          ENDIF.
          lv_message = |Preparazione MTE non riuscita: { exception_text( lx_error ) }|.
          GET TIME STAMP FIELD lv_now.
          UPDATE /eacm/mte_req
            SET status = 'E', changed_by = @sy-uname,
                changed_at = @lv_now, last_message = @lv_message
            WHERE request_uuid = @ls_request-request_uuid AND status = 'I'.
          COMMIT WORK AND WAIT.
      ENDTRY.
      lv_processed += 1.
    ENDDO.
  ENDMETHOD.

  METHOD refresh_statuses.
    SELECT * "#EC CI_ALL_FIELDS_NEEDED
    FROM /eacm/mte_req WHERE status = 'P'
      INTO TABLE @DATA(lt_request).
    LOOP AT lt_request INTO DATA(ls_request).
      SELECT status FROM /eacm/job_mte
        WHERE request_uuid = @ls_request-request_uuid
        INTO TABLE @DATA(lt_status).
      DATA(lv_completed) = 0.
      DATA(lv_errors) = 0.
      DATA(lv_pending) = 0.
      LOOP AT lt_status INTO DATA(ls_status).
        CASE ls_status-status.
          WHEN 'C'. lv_completed += 1.
          WHEN 'E'. lv_errors += 1.
          WHEN OTHERS. lv_pending += 1.
        ENDCASE.
      ENDLOOP.
      "Non dichiarare conclusa una richiesta con collegamenti mancanti.
      IF lines( lt_status ) <> ls_request-document_count.
        CONTINUE.
      ENDIF.
      DATA(lv_status) = COND /eacm/mte_req-status(
        WHEN lv_pending > 0 THEN 'P'
        WHEN lv_errors > 0 THEN 'E' ELSE 'C' ).
      DATA(lv_message) = |MTE: documenti { ls_request-document_count }, contabilizzati { lv_completed }, errori { lv_errors }, in attesa { lv_pending }. Dettagli in JOB_MTE tramite REQUEST_UUID.|.
      DATA lv_now TYPE /eacm/mte_req-changed_at.
      GET TIME STAMP FIELD lv_now.
      UPDATE /eacm/mte_req SET status = @lv_status,
        changed_by = @sy-uname, changed_at = @lv_now, last_message = @lv_message
        WHERE request_uuid = @ls_request-request_uuid AND status = 'P'.
    ENDLOOP.
    COMMIT WORK AND WAIT.
  ENDMETHOD.

  METHOD exception_text.
    DATA(lo_error) = ix_error.
    WHILE lo_error IS BOUND.
      rv_text = COND #( WHEN rv_text IS INITIAL THEN lo_error->get_text( )
        ELSE |{ rv_text }; { lo_error->get_text( ) }| ).
      lo_error = lo_error->previous.
    ENDWHILE.
  ENDMETHOD.

  METHOD schedule_processing_job.
    CONSTANTS lc_template_name TYPE cl_apj_rt_api=>ty_template_name VALUE '/EACM/APJT_MTE_POST'.
    DATA ls_start_info TYPE cl_apj_rt_api=>ty_start_info.
    DATA lv_start_at TYPE timestamp.

    TRY.
        GET TIME STAMP FIELD lv_start_at.
        lv_start_at = cl_abap_tstmp=>add_to_short(
          tstmp = lv_start_at
          secs  = iv_delay_seconds ).
        ls_start_info-timestamp = lv_start_at.

        cl_apj_rt_api=>schedule_job(
          EXPORTING
            iv_job_template_name = lc_template_name
            iv_job_text          = 'Contabilizzazione provvigioni maturate'
            is_start_info        = ls_start_info
          IMPORTING
            ev_jobname           = rs_result-jobname
            ev_jobcount          = rs_result-jobcount ).
        rs_result-start_at = lv_start_at.

      CATCH cx_root INTO DATA(lx_error).
        RAISE EXCEPTION TYPE /eacm/cx_eacm_posting
          EXPORTING
            iv_text = |Errore pianificazione Application Job MTE: { lx_error->get_text( ) }|.
    ENDTRY.
  ENDMETHOD.
ENDCLASS.


