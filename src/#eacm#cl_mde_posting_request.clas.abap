CLASS /eacm/cl_mde_posting_request DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    TYPES:
      BEGIN OF ty_schedule_result,
        jobname  TYPE cl_apj_rt_api=>ty_jobname,
        jobcount TYPE cl_apj_rt_api=>ty_jobcount,
        start_at TYPE timestamp,
      END OF ty_schedule_result.

    TYPES tt_selection TYPE STANDARD TABLE OF /eacm/cl_mde_posting=>ty_selection WITH EMPTY KEY.

    CLASS-METHODS enqueue
      IMPORTING is_selection TYPE /eacm/cl_mde_posting=>ty_selection
      RETURNING VALUE(rv_count) TYPE i
      RAISING /eacm/cx_eacm_posting.

    CLASS-METHODS save_pending.
    CLASS-METHODS clear_pending.

    CLASS-METHODS schedule_processing_job
      IMPORTING iv_delay_seconds TYPE i DEFAULT 30
      RETURNING VALUE(rs_result) TYPE ty_schedule_result
      RAISING /eacm/cx_eacm_posting.

  PRIVATE SECTION.
    TYPES:
      BEGIN OF ty_pending,
        selection TYPE /eacm/cl_mde_posting=>ty_selection,
        service TYPE REF TO /eacm/cl_mde_posting,
      END OF ty_pending,
      tt_pending TYPE STANDARD TABLE OF ty_pending WITH EMPTY KEY.
    CLASS-DATA gt_pending TYPE tt_pending.
ENDCLASS.



CLASS /EACM/CL_MDE_POSTING_REQUEST IMPLEMENTATION.


  METHOD enqueue.
    DATA(lo_service) = NEW /eacm/cl_mde_posting( ).
    rv_count = lo_service->count_status_requests( is_selection ).
    IF rv_count > 0.
      APPEND VALUE #( selection = is_selection service = lo_service ) TO gt_pending.
    ENDIF.
  ENDMETHOD.


  METHOD save_pending.
    DATA lt_pending_selection TYPE tt_selection.
    DATA lv_enqueued_count TYPE i.
    DATA lv_message TYPE string.
    DATA ls_selection TYPE /eacm/cl_mde_posting=>ty_selection.

    DATA(lt_pending) = gt_pending.
    CLEAR gt_pending.
    LOOP AT lt_pending INTO DATA(ls_pending_selection).
      APPEND ls_pending_selection-selection TO lt_pending_selection.
    ENDLOOP.
    IF lt_pending_selection IS INITIAL.
      RETURN.
    ENDIF.

    TRY.
        LOOP AT lt_pending INTO DATA(ls_pending).
          lv_enqueued_count += ls_pending-service->enqueue_status_requests(
            ls_pending-selection ).
        ENDLOOP.

        IF lv_enqueued_count > 0.
          DATA(ls_schedule) = schedule_processing_job( iv_delay_seconds = 30 ).
          lv_message = |Application Job MDE schedulato: { ls_schedule-jobname }/{ ls_schedule-jobcount }|.

          LOOP AT lt_pending_selection INTO ls_selection.
            NEW /eacm/cl_mde_posting( )->update_status_schedule_message(
              is_selection = ls_selection
              iv_message   = lv_message ).
          ENDLOOP.
        ENDIF.

      CATCH cx_root INTO DATA(lx_error).
        lv_message = lx_error->get_text( ).
        LOOP AT lt_pending_selection INTO ls_selection.
          NEW /eacm/cl_mde_posting( )->update_status_schedule_message(
            is_selection = ls_selection
            iv_message   = lv_message
            iv_status    = 'E' ).
        ENDLOOP.
    ENDTRY.
  ENDMETHOD.


  METHOD clear_pending.
    CLEAR gt_pending.
  ENDMETHOD.


  METHOD schedule_processing_job.
    CONSTANTS lc_template_name TYPE cl_apj_rt_api=>ty_template_name VALUE '/EACM/APJT_MDE_POST'.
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
            iv_job_text          = 'Contabilizzazione provvigioni maturande'
            is_start_info        = ls_start_info
          IMPORTING
            ev_jobname           = rs_result-jobname
            ev_jobcount          = rs_result-jobcount ).
        rs_result-start_at = lv_start_at.

      CATCH cx_root INTO DATA(lx_error).
        RAISE EXCEPTION TYPE /eacm/cx_eacm_posting
          EXPORTING
            iv_text = |Errore pianificazione Application Job MDE: { lx_error->get_text( ) }|.
    ENDTRY.
  ENDMETHOD.
ENDCLASS.
