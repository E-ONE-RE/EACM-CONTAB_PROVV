CLASS /eacm/cl_mte_test_request DEFINITION
  PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    CLASS-METHODS enqueue
      IMPORTING is_selection TYPE /eacm/cl_mte_posting=>ty_selection
      RETURNING VALUE(rv_uuid) TYPE sysuuid_x16
      RAISING /eacm/cx_eacm_posting.
    CLASS-METHODS save_pending.
    CLASS-METHODS clear_pending.
    CLASS-METHODS run_pending.
  PRIVATE SECTION.
    CONSTANTS gc_process_type TYPE /eacm/test_job-process_type VALUE 'MTE'.
    TYPES tt_request TYPE STANDARD TABLE OF /eacm/test_job WITH EMPTY KEY.
    TYPES tt_filter TYPE STANDARD TABLE OF /eacm/test_sel WITH EMPTY KEY.
    CLASS-DATA gt_request TYPE tt_request.
    CLASS-DATA gt_filter TYPE tt_filter.
    CLASS-METHODS schedule_job
      RETURNING VALUE(rv_message) TYPE string
      RAISING /eacm/cx_eacm_posting.
    CLASS-METHODS restore_selection
      IMPORTING is_request TYPE /eacm/test_job
      RETURNING VALUE(rs_selection) TYPE /eacm/cl_mte_posting=>ty_selection
      RAISING /eacm/cx_eacm_posting.
    CLASS-METHODS save_result
      IMPORTING iv_uuid TYPE sysuuid_x16
                it_result TYPE /eacm/cl_mte_posting=>tt_result.
ENDCLASS.



CLASS /EACM/CL_MTE_TEST_REQUEST IMPLEMENTATION.


  METHOD enqueue.
    "Nessuna lettura sorgenti / preparazione contabile nella richiesta RAP.
    IF is_selection-test_run <> abap_true.
      RAISE EXCEPTION TYPE /eacm/cx_eacm_posting
        EXPORTING iv_text = 'La coda di simulazione accetta solo richieste di test.'.
    ENDIF.
    TRY.
        rv_uuid = cl_system_uuid=>create_uuid_x16_static( ).
      CATCH cx_uuid_error INTO DATA(lx_uuid).
        RAISE EXCEPTION TYPE /eacm/cx_eacm_posting
          EXPORTING iv_text = lx_uuid->get_text( ).
    ENDTRY.
    DATA lv_now TYPE /eacm/test_job-created_at.
    GET TIME STAMP FIELD lv_now.
    APPEND VALUE #(
      process_type         = gc_process_type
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
      last_message         = 'Simulazione MTE in attesa di pianificazione'
    ) TO gt_request.
    LOOP AT is_selection-agent_range INTO DATA(ls_range_a).
      APPEND VALUE #( process_type = gc_process_type
        request_uuid = rv_uuid filter_kind = 'A'
        sequence_no = sy-tabix range_sign = ls_range_a-sign
        range_option = ls_range_a-option
        range_low = ls_range_a-low range_high = ls_range_a-high
      ) TO gt_filter.
    ENDLOOP.
    LOOP AT is_selection-agent_type_range INTO DATA(ls_range_t).
      APPEND VALUE #( process_type = gc_process_type
        request_uuid = rv_uuid filter_kind = 'T'
        sequence_no = sy-tabix range_sign = ls_range_t-sign
        range_option = ls_range_t-option
        range_low = ls_range_t-low range_high = ls_range_t-high
      ) TO gt_filter.
    ENDLOOP.
    LOOP AT is_selection-sales_org_range INTO DATA(ls_range_s).
      APPEND VALUE #( process_type = gc_process_type
        request_uuid = rv_uuid filter_kind = 'S'
        sequence_no = sy-tabix range_sign = ls_range_s-sign
        range_option = ls_range_s-option
        range_low = ls_range_s-low range_high = ls_range_s-high
      ) TO gt_filter.
    ENDLOOP.
    LOOP AT is_selection-commission_class_range INTO DATA(ls_range_c).
      APPEND VALUE #( process_type = gc_process_type
        request_uuid = rv_uuid filter_kind = 'C'
        sequence_no = sy-tabix range_sign = ls_range_c-sign
        range_option = ls_range_c-option
        range_low = ls_range_c-low range_high = ls_range_c-high
      ) TO gt_filter.
    ENDLOOP.
    LOOP AT is_selection-billing_document_range INTO DATA(ls_range_b).
      APPEND VALUE #( process_type = gc_process_type
        request_uuid = rv_uuid filter_kind = 'B'
        sequence_no = sy-tabix range_sign = ls_range_b-sign
        range_option = ls_range_b-option
        range_low = ls_range_b-low range_high = ls_range_b-high
      ) TO gt_filter.
    ENDLOOP.
    LOOP AT is_selection-facsimile_period_range INTO DATA(ls_range_f).
      APPEND VALUE #( process_type = gc_process_type
        request_uuid = rv_uuid filter_kind = 'F'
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

    "Commit gestito dal framework RAP, come per le richieste definitive.
    INSERT /eacm/test_job FROM TABLE @lt_request.
    IF lt_filter IS NOT INITIAL.
      INSERT /eacm/test_sel FROM TABLE @lt_filter.
    ENDIF.
    TRY.
        DATA(lv_message) = schedule_job( ).
        LOOP AT lt_request INTO DATA(ls_request).
          UPDATE /eacm/test_job SET last_message = @lv_message
            WHERE process_type = @gc_process_type
              AND request_uuid = @ls_request-request_uuid.
        ENDLOOP.
      CATCH cx_root INTO DATA(lx_schedule).
        LOOP AT lt_request INTO ls_request.
          "Conserva anche l'errore completo nella tabella messaggi.
          save_result( iv_uuid = ls_request-request_uuid
            it_result = VALUE #( ( type = 'E'
              message_text = lx_schedule->get_text( ) ) ) ).
        ENDLOOP.
    ENDTRY.
  ENDMETHOD.


  METHOD schedule_job.
    DATA ls_start_info TYPE cl_apj_rt_api=>ty_start_info.
    DATA lv_start_at TYPE timestamp.
    TRY.
        GET TIME STAMP FIELD lv_start_at.
        ls_start_info-timestamp = cl_abap_tstmp=>add_to_short(
          tstmp = lv_start_at secs = 30 ).
        cl_apj_rt_api=>schedule_job(
          EXPORTING
            iv_job_template_name = '/EACM/APJT_MTE_TEST'
            iv_job_text = 'Simulazione contabilizzazione MTE'
            is_start_info = ls_start_info
          IMPORTING
            ev_jobname = DATA(lv_jobname)
            ev_jobcount = DATA(lv_jobcount) ).
        rv_message = |Application Job TEST MTE schedulato: { lv_jobname }/{ lv_jobcount }|.
      CATCH cx_root INTO DATA(lx_error).
        RAISE EXCEPTION TYPE /eacm/cx_eacm_posting
          EXPORTING iv_text = |Errore pianificazione test MTE: { lx_error->get_text( ) }|.
    ENDTRY.
  ENDMETHOD.


  METHOD restore_selection.
    IF is_request-process_type <> gc_process_type.
      RAISE EXCEPTION TYPE /eacm/cx_eacm_posting
        EXPORTING iv_text = 'Il job di simulazione MTE accetta solo richieste MTE.'.
    ENDIF.
    "Il flag non viene deserializzato: questo percorso forza SEMPRE il test.
    rs_selection = VALUE #(
      test_run                 = abap_true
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
    TEST-SEAM read_test_filters.
      SELECT * FROM /eacm/test_sel
        WHERE process_type = @gc_process_type
          AND request_uuid = @is_request-request_uuid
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
            EXPORTING iv_text = 'Tipo filtro simulazione MTE non riconosciuto.'.
      ENDCASE.
    ENDLOOP.
  ENDMETHOD.


  METHOD run_pending.
    SELECT * FROM /eacm/test_job
      WHERE process_type = @gc_process_type AND status = 'I'
      ORDER BY created_at, request_uuid
      INTO TABLE @DATA(lt_request).
    LOOP AT lt_request INTO DATA(ls_request).
      DATA lv_now TYPE /eacm/test_job-changed_at.
      GET TIME STAMP FIELD lv_now.
      "Acquisizione atomica: due job non elaborano la stessa simulazione.
      UPDATE /eacm/test_job
        SET status = 'W', changed_by = @sy-uname, changed_at = @lv_now,
            last_message = 'Simulazione MTE in elaborazione'
        WHERE process_type = @gc_process_type
              AND request_uuid = @ls_request-request_uuid AND status = 'I'.
      IF sy-dbcnt = 0.
        CONTINUE.
      ENDIF.
      COMMIT WORK AND WAIT.
      DATA lt_result TYPE /eacm/cl_mte_posting=>tt_result.
      CLEAR lt_result.
      TRY.
          DATA(ls_selection) = restore_selection( ls_request ).
          "Non richiamare process_status: e' il percorso del definitivo.
          lt_result = NEW /eacm/cl_mte_posting( )->run( ls_selection ).
        CATCH cx_root INTO DATA(lx_error).
          APPEND VALUE #( type = 'E' message_text = lx_error->get_text( ) )
            TO lt_result.
      ENDTRY.
      save_result( iv_uuid = ls_request-request_uuid it_result = lt_result ).
      COMMIT WORK AND WAIT.
    ENDLOOP.
  ENDMETHOD.


  METHOD save_result.
    DATA lt_message TYPE STANDARD TABLE OF /eacm/test_msg WITH EMPTY KEY.
    DATA lv_error_count TYPE i.
    DATA lv_warning_count TYPE i.
    LOOP AT it_result INTO DATA(ls_result).
      DATA(lv_message_no) = sy-tabix.
      IF ls_result-type CA 'EAX'.
        lv_error_count += 1.
      ELSEIF ls_result-type = 'W'.
        lv_warning_count += 1.
      ENDIF.
      "Il testo completo viene diviso in parti, senza troncamento.
      DATA(lv_text) = ls_result-message_text.
      DATA(lv_offset) = 0.
      DATA(lv_part_no) = 0.
      DO.
        lv_part_no += 1.
        DATA(lv_length) = nmin( val1 = 1333 val2 = strlen( lv_text ) - lv_offset ).
        APPEND VALUE #( process_type = gc_process_type
          request_uuid = iv_uuid message_no = lv_message_no
          part_no = lv_part_no message_type = ls_result-type agent = ls_result-agent
          currency = ls_result-currency amount = ls_result-amount
          source_count = ls_result-source_count
          message_text = substring( val = lv_text off = lv_offset len = lv_length )
        ) TO lt_message.
        lv_offset += lv_length.
        IF lv_offset >= strlen( lv_text ).
          EXIT.
        ENDIF.
      ENDDO.
    ENDLOOP.
    TEST-SEAM persist_test_result.
      DELETE FROM /eacm/test_msg
        WHERE process_type = @gc_process_type AND request_uuid = @iv_uuid.
      IF lt_message IS NOT INITIAL.
        INSERT /eacm/test_msg FROM TABLE @lt_message.
      ENDIF.
      DATA lv_now TYPE /eacm/test_job-changed_at.
      GET TIME STAMP FIELD lv_now.
      DATA(lv_status) = COND /eacm/test_job-status(
        WHEN lv_error_count > 0 THEN 'E' ELSE 'C' ).
      DATA(lv_summary) = |Simulazione MTE terminata: messaggi { lines( it_result ) }, errori { lv_error_count }, avvisi { lv_warning_count }.|.
      UPDATE /eacm/test_job
        SET status = @lv_status, changed_by = @sy-uname, changed_at = @lv_now,
            last_message = @lv_summary
        WHERE process_type = @gc_process_type AND request_uuid = @iv_uuid.
    END-TEST-SEAM.
  ENDMETHOD.
ENDCLASS.
