*"* use this source file for your ABAP unit test classes
"SQL Test Double Framework: nessuna tabella reale e nessuna API contabile.
CLASS ltc_mte_queue DEFINITION DEFERRED.
CLASS /eacm/cl_mte_posting_request DEFINITION LOCAL FRIENDS ltc_mte_queue.

CLASS ltc_mte_queue DEFINITION FINAL FOR TESTING
  DURATION SHORT RISK LEVEL HARMLESS.
  PUBLIC SECTION.
    "Dati accessibili al codice delle TEST-INJECTION.
    CLASS-DATA preparation_calls TYPE i.
    CONSTANTS gc_job TYPE sysuuid_x16 VALUE '11111111111111111111111111111111'.
  PRIVATE SECTION.
    CLASS-DATA environment TYPE REF TO if_osql_test_environment.
    CLASS-METHODS class_setup.
    CLASS-METHODS class_teardown.
    METHODS setup.
    METHODS teardown.
    METHODS selection RETURNING VALUE(rs_selection) TYPE /eacm/cl_mte_posting=>ty_selection.
    METHODS enqueue_is_lightweight FOR TESTING RAISING cx_static_check.
    METHODS filters_round_trip FOR TESTING RAISING cx_static_check.
    METHODS rejects_simulation FOR TESTING RAISING cx_static_check.
    METHODS rejects_unknown_filter FOR TESTING RAISING cx_static_check.
    METHODS schedule_failure_keeps_queue FOR TESTING RAISING cx_static_check.
    METHODS prepare_once_and_limit FOR TESTING RAISING cx_static_check.
    METHODS preparation_rolls_back FOR TESTING RAISING cx_static_check.
    METHODS prepare_document_link FOR TESTING RAISING cx_static_check.
    METHODS aggregate_status FOR TESTING RAISING cx_static_check.
ENDCLASS.

CLASS ltc_mte_queue IMPLEMENTATION.
  METHOD class_setup.
    environment = cl_osql_test_environment=>create(
      i_dependency_list = VALUE #( ( '/EACM/MTE_REQ' ) ( '/EACM/MTE_SEL' )
                                   ( '/EACM/JOB_MTE' ) ) ).
  ENDMETHOD.
  METHOD class_teardown.
    environment->destroy( ).
  ENDMETHOD.
  METHOD setup.
    environment->clear_doubles( ).
    /eacm/cl_mte_posting_request=>clear_pending( ).
    CLEAR preparation_calls.
  ENDMETHOD.
  METHOD teardown.
    /eacm/cl_mte_posting_request=>clear_pending( ).
  ENDMETHOD.

  METHOD selection.
    rs_selection = VALUE #(
      company_code = '9730' document_date = '20261125' posting_date = '20261125'
      accounting_document_type = 'SA' assignment_reference = 'RIF'
      assignment_rule = '01' text_rule = '02' item_text = 'Test coda MTE'
      external_reference = 'EXT' use_document_date_rate = abap_true
      agent_range = VALUE #( ( sign = 'I' option = 'BT' low = '100' high = '200' )
                              ( sign = 'E' option = 'EQ' low = '150' ) )
      agent_type_range = VALUE #( ( sign = 'I' option = 'EQ' low = '01' ) )
      sales_org_range = VALUE #( ( sign = 'I' option = 'EQ' low = 'IT33' ) )
      commission_class_range = VALUE #( ( sign = 'I' option = 'EQ' low = 'TEST' ) )
      billing_document_range = VALUE #( ( sign = 'I' option = 'EQ' low = '0000026633' ) )
      facsimile_period_range = VALUE #( ( sign = 'I' option = 'EQ' low = '202611' ) ) ).
  ENDMETHOD.

  METHOD enqueue_is_lightweight.
    "Sorgenti/configurazione NON sono dipendenze del test: l'accodamento
    "deve riuscire senza leggerle, anche con selezione non ancora validata.
    DATA(lv_uuid) = /eacm/cl_mte_posting_request=>enqueue_request( VALUE #( ) ).
    cl_abap_unit_assert=>assert_not_initial( act = lv_uuid ).
    cl_abap_unit_assert=>assert_equals(
      act = lines( /eacm/cl_mte_posting_request=>gt_request ) exp = 1 ).
    SELECT COUNT( * )                                   "#EC CI_NOWHERE
    FROM /eacm/mte_req
    INTO @DATA(lv_count).
    cl_abap_unit_assert=>assert_equals( act = lv_count exp = 0 ).
    SELECT COUNT( * )                                   "#EC CI_NOWHERE
    FROM /eacm/job_mte INTO @lv_count.
    cl_abap_unit_assert=>assert_equals( act = lv_count exp = 0 ).
  ENDMETHOD.

  METHOD filters_round_trip.
    DATA(ls_selection) = selection( ).
    DATA(lv_uuid) = /eacm/cl_mte_posting_request=>enqueue_request( ls_selection ).
    DATA(lt_filters) = /eacm/cl_mte_posting_request=>gt_filter.
    LOOP AT lt_filters ASSIGNING FIELD-SYMBOL(<filter>).
      <filter>-client = sy-mandt.
    ENDLOOP.
    environment->insert_test_data( lt_filters ).
    DATA(ls_restored) = /eacm/cl_mte_posting_request=>restore_selection(
      /eacm/cl_mte_posting_request=>gt_request[ request_uuid = lv_uuid ] ).
    ls_selection-defer_status_update = abap_true.
    cl_abap_unit_assert=>assert_equals( act = ls_restored exp = ls_selection ).
  ENDMETHOD.

  METHOD rejects_simulation.
    DATA(ls_selection) = selection( ).
    ls_selection-test_run = abap_true.
    TRY.
        /eacm/cl_mte_posting_request=>enqueue_request( ls_selection ).
      CATCH /eacm/cx_eacm_posting.
        cl_abap_unit_assert=>assert_initial( act = /eacm/cl_mte_posting_request=>gt_request ).
        RETURN.
    ENDTRY.
    cl_abap_unit_assert=>fail( msg = 'La coda definitiva deve rifiutare il test.' ).
  ENDMETHOD.

  METHOD rejects_unknown_filter.
    DATA(lv_uuid) = /eacm/cl_mte_posting_request=>enqueue_request( selection( ) ).
    DATA lt_filters TYPE /eacm/cl_mte_posting_request=>tt_filter.
    lt_filters = VALUE #( ( client = sy-mandt request_uuid = lv_uuid
                            filter_kind = '?' sequence_no = 1 ) ).
    environment->insert_test_data( lt_filters ).
    TRY.
        /eacm/cl_mte_posting_request=>restore_selection(
          /eacm/cl_mte_posting_request=>gt_request[ request_uuid = lv_uuid ] ).
      CATCH /eacm/cx_eacm_posting.
        RETURN.
    ENDTRY.
    cl_abap_unit_assert=>fail( msg = 'Un filtro sconosciuto non deve ampliare la selezione.' ).
  ENDMETHOD.

  METHOD schedule_failure_keeps_queue.
    TEST-INJECTION schedule_post_job.
      RAISE EXCEPTION TYPE /eacm/cx_eacm_posting
        EXPORTING
          iv_text = 'Errore pianificazione simulato'.
    END-TEST-INJECTION.
    DATA(lv_uuid) = /eacm/cl_mte_posting_request=>enqueue_request( selection( ) ).
    /eacm/cl_mte_posting_request=>save_pending( ).
    SELECT SINGLE status, last_message
    FROM /eacm/mte_req WHERE request_uuid = @lv_uuid
      INTO @DATA(ls_request).
    cl_abap_unit_assert=>assert_equals( act = ls_request-status exp = 'I' ).
    cl_abap_unit_assert=>assert_char_cp(
      act = ls_request-last_message exp = '*Errore pianificazione simulato*' ).
    SELECT COUNT( * ) FROM /eacm/mte_sel WHERE request_uuid = @lv_uuid
      INTO @DATA(lv_filters).
    cl_abap_unit_assert=>assert_equals( act = lv_filters exp = 7 ).
    cl_abap_unit_assert=>assert_initial( act = /eacm/cl_mte_posting_request=>gt_request ).
  ENDMETHOD.

  METHOD prepare_once_and_limit.
    TEST-INJECTION prepare_post_request.
      ltc_mte_queue=>preparation_calls += 1.
      lv_count = 0.
      CLEAR lt_status.
    END-TEST-INJECTION.
    DATA(lv_a) = /eacm/cl_mte_posting_request=>enqueue_request( selection( ) ).
    DATA(lv_b) = /eacm/cl_mte_posting_request=>enqueue_request( selection( ) ).
    DATA(lt_request) = /eacm/cl_mte_posting_request=>gt_request.
    LOOP AT lt_request ASSIGNING FIELD-SYMBOL(<request>).
      <request>-client = sy-mandt.
    ENDLOOP.
    environment->insert_test_data( lt_request ).
    /eacm/cl_mte_posting_request=>prepare_pending( iv_max_requests = 1 ).
    SELECT COUNT( * ) FROM /eacm/mte_req WHERE status = 'I' INTO @DATA(lv_pending).
    cl_abap_unit_assert=>assert_equals( act = lv_pending exp = 1 ).
    /eacm/cl_mte_posting_request=>prepare_pending( iv_max_requests = 1 ).
    /eacm/cl_mte_posting_request=>prepare_pending( iv_max_requests = 1 ).
    cl_abap_unit_assert=>assert_equals( act = preparation_calls exp = 2 ).
    SELECT COUNT( * ) FROM /eacm/mte_req WHERE status = 'C' INTO @DATA(lv_done).
    cl_abap_unit_assert=>assert_equals( act = lv_done exp = 2 ).
  ENDMETHOD.

  METHOD preparation_rolls_back.
    TEST-INJECTION prepare_post_request.
      DATA(ls_partial_status) = VALUE /eacm/job_mte(
        job_uuid = ltc_mte_queue=>gc_job status = 'I' ).
      INSERT /eacm/job_mte FROM @ls_partial_status.
      RAISE EXCEPTION TYPE /eacm/cx_eacm_posting
        EXPORTING
          iv_text = 'Preparazione interrotta dopo prima testata'.
    END-TEST-INJECTION.
    DATA(lv_uuid) = /eacm/cl_mte_posting_request=>enqueue_request( selection( ) ).
    DATA(lt_request) = /eacm/cl_mte_posting_request=>gt_request.
    LOOP AT lt_request ASSIGNING FIELD-SYMBOL(<request>).
      <request>-client = sy-mandt.
    ENDLOOP.
    environment->insert_test_data( lt_request ).
    /eacm/cl_mte_posting_request=>prepare_pending( ).
    SELECT COUNT( * )                                   "#EC CI_NOWHERE
    FROM /eacm/job_mte INTO @DATA(lv_count).
    cl_abap_unit_assert=>assert_equals( act = lv_count exp = 0 ).
    SELECT SINGLE status FROM /eacm/mte_req WHERE request_uuid = @lv_uuid
      INTO @DATA(lv_status).
    cl_abap_unit_assert=>assert_equals( act = lv_status exp = 'E' ).
  ENDMETHOD.

  METHOD prepare_document_link.
    TEST-INJECTION prepare_post_request.
      DATA(ls_created_status) = VALUE /eacm/job_mte(
        job_uuid = ltc_mte_queue=>gc_job status = 'I' ).
      INSERT /eacm/job_mte FROM @ls_created_status.
      lt_status = VALUE #( ( ls_created_status ) ).
      lv_count = 1.
    END-TEST-INJECTION.
    DATA(lv_uuid) = /eacm/cl_mte_posting_request=>enqueue_request( selection( ) ).
    DATA(lt_request) = /eacm/cl_mte_posting_request=>gt_request.
    LOOP AT lt_request ASSIGNING FIELD-SYMBOL(<request>).
      <request>-client = sy-mandt.
    ENDLOOP.
    environment->insert_test_data( lt_request ).
    /eacm/cl_mte_posting_request=>prepare_pending( ).
    SELECT SINGLE *                           "#EC CI_ALL_FIELDS_NEEDED
    FROM /eacm/job_mte WHERE job_uuid = @gc_job
      INTO @DATA(ls_document).
    cl_abap_unit_assert=>assert_equals( act = ls_document-request_uuid exp = lv_uuid ).
    SELECT SINGLE *                           "#EC CI_ALL_FIELDS_NEEDED
    FROM /eacm/mte_req WHERE request_uuid = @lv_uuid
      INTO @DATA(ls_request).
    cl_abap_unit_assert=>assert_equals( act = ls_request-status exp = 'P' ).
    cl_abap_unit_assert=>assert_equals( act = ls_request-document_count exp = 1 ).
    UPDATE /eacm/job_mte SET status = 'C' WHERE job_uuid = @gc_job.
    /eacm/cl_mte_posting_request=>refresh_statuses( ).
    SELECT SINGLE status FROM /eacm/mte_req WHERE request_uuid = @lv_uuid
      INTO @DATA(lv_status).
    cl_abap_unit_assert=>assert_equals( act = lv_status exp = 'C' ).
  ENDMETHOD.

  METHOD aggregate_status.
    DATA lt_request TYPE /eacm/cl_mte_posting_request=>tt_request.
    lt_request = VALUE #( ( client = sy-mandt request_uuid = gc_job
                            status = 'P' document_count = 2 ) ).
    environment->insert_test_data( lt_request ).
    DATA lt_jobs TYPE STANDARD TABLE OF /eacm/job_mte WITH EMPTY KEY.
    lt_jobs = VALUE #( ( client = sy-mandt job_uuid = gc_job request_uuid = gc_job status = 'C' )
      ( client = sy-mandt job_uuid = '22222222222222222222222222222222'
        request_uuid = gc_job status = 'I' ) ).
    environment->insert_test_data( lt_jobs ).
    /eacm/cl_mte_posting_request=>refresh_statuses( ).
    SELECT SINGLE status FROM /eacm/mte_req WHERE request_uuid = @gc_job INTO @DATA(lv_status).
    cl_abap_unit_assert=>assert_equals( act = lv_status exp = 'P' ).
    UPDATE /eacm/job_mte SET status = 'E' WHERE status = 'I'.
    /eacm/cl_mte_posting_request=>refresh_statuses( ).
    SELECT SINGLE status FROM /eacm/mte_req WHERE request_uuid = @gc_job INTO @lv_status.
    cl_abap_unit_assert=>assert_equals( act = lv_status exp = 'E' ).
  ENDMETHOD.
ENDCLASS.

